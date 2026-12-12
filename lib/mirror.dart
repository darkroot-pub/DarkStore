import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';

import 'mirror_codec.dart';
import 'sb.dart';

/// What one sync did, per dataset: a row count, or why it was skipped / failed.
class MirrorReport {
  final Map<String, String> lines;
  final bool ok;
  const MirrorReport(this.lines, this.ok);

  @override
  String toString() => lines.entries.map((e) => '${e.key}: ${e.value}').join('\n');
}

/// Keeps a copy of the store's PUBLIC data in Firebase Realtime Database (`mirror/<name>`), so the
/// user app can still show the catalogue and the public settings when Supabase does not answer.
///
/// Nothing personal is copied (no users, chats, reviews, submissions). The rows are the raw
/// Supabase rows, packed by [MirrorCodec]. A sync runs when the admin asks for it (Tools tab),
/// a little after any admin change, and when the app opens with an old copy.
class Mirror {
  Mirror._();

  static const names = ['apps', 'app_config', 'banners', 'notices', 'collections'];

  /// The settings the store app reads (the same list as `ConfigKeys.all` in the store app; keep
  /// the two in step). Only these are copied, so any other setting stays private.
  static const configKeys = <String>[
    'announceConfig', 'featureFlags', 'supportConfig', 'faqConfig', 'homeLayout', 'shareConfig',
    'recommendConfig', 'chatRules', 'searchConfig', 'reviewConfig', 'appBoxUiConfig',
    'publishGuideConfig', 'siteConfig', 'downloadsConfig', 'navUiConfig', 'premiumUiConfig',
    'profileUiConfig', 'sourceBlocklist', 'adsConfig', 'auctionConfig', 'maintenanceConfig',
    'unityAdsConfig', 'eventConfig',
  ];

  /// The columns of a catalogue row (the store app's list columns).
  static const _appCols =
      'id,package_name,name,version,version_code,description,category,apk_url,logo,screenshots,'
      'video_url,expected_release,size,price,rating,owner_uid,submitted_by,developer,developer_name,'
      'has_ads,is_approved,is_featured,is_popular,is_premium,is_recent,is_upcoming,is_suspended,'
      'suspension_reason,is_on_hold,hold_reason,hold_at,created_at,download_count,show_downloads';
  static const _bannerCols =
      'id,title,subtitle,image_url,button_text,target_type,target_value,is_active,sort_order,created_at,ends_at';
  static const _collectionCols =
      'id,title,title_hi,title_ne,subtitle,subtitle_hi,subtitle_ne,color,image_url,sort_order,created_at,is_active,collection_apps(app_id,position)';

  static DatabaseReference _ref(String p) => FirebaseDatabase.instance.ref(p);
  static int _now() => DateTime.now().millisecondsSinceEpoch;

  /// True while a sync is running.
  static final ValueNotifier<bool> syncing = ValueNotifier<bool>(false);

  static Timer? _timer;
  static bool _again = false;
  static int _lastAuto = 0;

  // ---- reading the public rows (same queries as the store app) -------------------------------

  static Future<List<Object?>> _apps() async {
    final all = <Object?>[];
    const page = 500;
    for (var from = 0;; from += page) {
      final rows = await Sb.c
          .from('apps_public')
          .select(_appCols)
          .eq('is_approved', true)
          .eq('is_suspended', false)
          .eq('is_on_hold', false)
          .order('created_at', ascending: false)
          .order('id')
          .range(from, from + page - 1);
      final l = rows as List;
      all.addAll(l);
      if (l.length < page) break;
    }
    return all;
  }

  static Future<List<Object?>> _read(String name) async {
    switch (name) {
      case 'apps':
        return _apps();
      case 'app_config':
        return await Sb.c.from('app_config').select('key,value').inFilter('key', configKeys) as List;
      case 'banners':
        return await Sb.c.from('banners').select(_bannerCols).eq('is_active', true).order('sort_order').limit(30) as List;
      case 'notices':
        return await Sb.c
            .from('notices')
            .select('id,title,message,image_url,target_app_id,created_at')
            .order('created_at', ascending: false)
            .limit(100) as List;
      case 'collections':
        return await Sb.c
            .from('collections')
            .select(_collectionCols)
            .eq('is_active', true)
            .order('sort_order')
            .order('position', referencedTable: 'collection_apps') as List;
    }
    throw ArgumentError('unknown dataset $name');
  }

  // ---- sync ----------------------------------------------------------------------------------

  /// Copies every dataset now. A dataset that comes back empty is NOT written when the copy
  /// already has rows (an empty read is more likely a hiccup than a store with nothing in it), and
  /// one dataset failing never stops the others.
  static Future<MirrorReport> sync() async {
    if (syncing.value) return const MirrorReport({'sync': 'already running'}, true);
    syncing.value = true;
    final lines = <String, String>{};
    var ok = true;
    try {
      for (final n in names) {
        try {
          final rows = await _read(n);
          if (rows.isEmpty) {
            final had = await _ref('mirror/$n/n').get();
            if (had.exists && ((had.value as num?) ?? 0) > 0) {
              lines[n] = 'skipped (read 0 rows, kept the old copy)';
              continue;
            }
          }
          await _ref('mirror/$n').set(MirrorCodec.encode(rows, nowMs: _now()));
          lines[n] = '${rows.length} rows';
        } catch (e) {
          ok = false;
          lines[n] = 'failed: $e';
        }
      }
      if (ok) {
        await _ref('mirror/meta').set({'at': _now(), 'by': FirebaseAuth.instance.currentUser?.email ?? ''});
      }
    } catch (e) {
      ok = false;
      lines['sync'] = 'failed: $e';
    } finally {
      syncing.value = false;
    }
    return MirrorReport(lines, ok);
  }

  /// When the last complete sync finished (ms since epoch); 0 when there is none or it can not be read.
  static Future<int> lastSyncMs() async {
    try {
      final v = (await _ref('mirror/meta/at').get()).value;
      return v is num ? v.toInt() : 0;
    } catch (_) {
      return 0;
    }
  }

  /// Syncs a little after an admin change: waits [delay] so a burst of edits becomes ONE sync, and
  /// never runs more often than every two minutes. Errors are swallowed (it is a background job).
  static void scheduleSoon({Duration delay = const Duration(seconds: 6)}) {
    if (_timer?.isActive ?? false) return;
    final since = _now() - _lastAuto;
    final wait = since >= 120000 ? delay : Duration(milliseconds: 120000 - since);
    _timer = Timer(wait, () async {
      _lastAuto = _now();
      try {
        final r = await sync();
        if (!r.ok) debugPrint('Mirror auto-sync: $r');
      } catch (e) {
        debugPrint('Mirror auto-sync failed: $e');
      }
      if (_again) {
        _again = false;
        scheduleSoon();
      }
    });
  }

  /// When the app opens: syncs if the copy is older than [maxAge] (or missing).
  static Future<void> syncIfStale({Duration maxAge = const Duration(hours: 1)}) async {
    try {
      final at = await lastSyncMs();
      if (_now() - at > maxAge.inMilliseconds) {
        _lastAuto = _now();
        final r = await sync();
        if (!r.ok) debugPrint('Mirror start-sync: $r');
      }
    } catch (e) {
      debugPrint('Mirror start-sync failed: $e');
    }
  }
}
