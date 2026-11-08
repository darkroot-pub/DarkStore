import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_model.dart';
import 'orion_arch.dart';
import 'orion_catalog.dart';
import 'orion_logic.dart';
import 'orion_models.dart';
import 'orion_release_resolver.dart';

/// One entry point for everything install-related about Orion apps.
///
/// Source order (Orion's own): the release mirror (every stream, every CPU
/// build) -> variants / static link from apps.json -> the live forge API.
/// The build is always the one that matches this phone's CPU.
class OrionService {
  OrionService._();

  static Future<OrionApp?> _appFor(AppModel app) async {
    var o = OrionCatalog.byAppId(app.id);
    if (o == null && OrionCatalog.data == null) {
      try {
        await OrionCatalog.load();
      } catch (_) {}
      o = OrionCatalog.byAppId(app.id);
    }
    return o;
  }

  static bool _direct(String u) {
    final l = u.toLowerCase();
    final path = Uri.tryParse(l)?.path ?? '';
    return path.endsWith('.apk') ||
        l.contains('/releases/download/') ||
        l.contains('/releases/latest/download/') ||
        l.contains('objects.githubusercontent.com/');
  }

  // ───────────── stream choice (Stable / Beta / Alpha / Nightly) ─────────────

  static Future<String> streamOf(String appId) async {
    try {
      final p = await SharedPreferences.getInstance();
      final s = p.getString('orion_stream_$appId') ?? 'Stable';
      return kOrionStreams.contains(s) ? s : 'Stable';
    } catch (_) {
      return 'Stable';
    }
  }

  static Future<void> setStream(String appId, String stream) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('orion_stream_$appId', stream);
    } catch (_) {}
  }

  // ───────────── install ─────────────

  static Future<OrionInstallPlan> planInstall(AppModel app,
      {CancelToken? cancel}) async {
    final o = await _appFor(app);
    if (o == null) {
      throw const OrionException(
          'This app\'s download details are missing. Refresh the catalogue and try again.');
    }
    final abis = await OrionArch.deviceAbis();
    final preferred = await OrionArch.preferred(app.id);
    final stream = await streamOf(app.id);

    // 1) release mirror: the chosen stream's newest release
    final opt = o.optionFor(stream);
    if (opt != null && opt.variants.isNotEmpty) {
      final v = OrionArch.pickVariant(opt.variants, abis, preferred: preferred);
      if (v == null) {
        throw OrionException(
            'This release has no build for your phone (${abis.first}).');
      }
      await _setPending(app.id, opt.version);
      return OrionInstallPlan(
          url: v.url,
          direct: _direct(v.url),
          version: opt.version,
          stream: opt.type,
          arch: v.arch,
          size: v.size ?? 0);
    }

    // 2) variants / static link straight from apps.json
    if (o.variants.isNotEmpty) {
      final v = OrionArch.pickVariant(o.variants, abis, preferred: preferred);
      if (v != null) {
        return OrionInstallPlan(
            url: v.url, direct: _direct(v.url), version: o.latestVersion, arch: v.arch);
      }
    }
    if (o.downloadUrl.isNotEmpty && o.downloadUrl != '#') {
      return OrionInstallPlan(
          url: o.downloadUrl,
          direct: _direct(o.downloadUrl),
          version: o.latestVersion);
    }

    // 3) live release lookup (mirror had nothing for this repo)
    if (o.forge != OrionForge.none) {
      final rel = await OrionReleaseResolver.instance.latest(o, cancel: cancel);
      final a = rel == null
          ? null
          : OrionArch.pick(rel.assets, abis, preferred: preferred);
      if (rel != null && a != null) {
        await _setPending(app.id, rel.version);
        return OrionInstallPlan(
            url: a.url,
            version: rel.version,
            assetName: a.name,
            arch: a.arch,
            size: a.size,
            sha256: a.sha256);
      }
      if (rel != null) {
        throw OrionException(
            'This release has no build for your phone (${abis.first}).');
      }
    }
    throw const OrionException(
        'No APK is published for this app yet. Open its page to download.');
  }

  // ───────────── updates ─────────────

  static Future<void> _setPending(String appId, String version) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('orion_pending_$appId', version);
    } catch (_) {}
  }

  /// Version the store would install now (for "Update to …").
  static Future<String> offeredVersion(AppModel app) async {
    final o = await _appFor(app);
    if (o == null) return app.version;
    return preferredVersion(o, await streamOf(app.id));
  }

  /// install | update | open. Orion apps carry no version code, so this is
  /// decided from version names plus the build the store itself installed.
  static Future<String> actionFor(AppModel app, String? installedName) async {
    if (installedName == null || installedName.isEmpty) return 'install';
    final o = await _appFor(app);
    if (o == null) return 'open';
    final stream = await streamOf(app.id);
    OrionInstalledBuild? build;
    try {
      final p = await SharedPreferences.getInstance();
      final rec = p.getString('orion_build_${app.id}');
      if (rec != null) {
        final parts = rec.split('\u0001');
        if (parts.length == 2) build = OrionInstalledBuild(parts[0], parts[1]);
      }
      if (build == null || build.versionName != installedName) {
        final pending = p.getString('orion_pending_${app.id}');
        if (pending != null && pending.isNotEmpty) {
          build = OrionInstalledBuild(installedName, pending);
          await p.setString('orion_build_${app.id}', '$installedName\u0001$pending');
          await p.remove('orion_pending_${app.id}');
        }
      }
    } catch (_) {}
    return hasAvailableUpdate(o, installedName, stream: stream, build: build)
        ? 'update'
        : 'open';
  }

  // ───────────── release notes ─────────────

  static final Map<String, String> _notes = {};

  /// Notes for one release tag, cleaned for display. Null when they could
  /// not be fetched; '' when the release has none.
  static Future<String?> releaseNotes(OrionApp app, String tag) async {
    final api = releaseNotesApi(app, tag);
    if (api == null) return null;
    final (url, field) = api;
    final hit = _notes[url];
    if (hit != null) return hit;
    try {
      final r = await http.get(Uri.parse(url), headers: const {
        'User-Agent': 'DarkStore',
        'Accept': 'application/vnd.github+json',
      }).timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) return null;
      final body = (await compute(_decode, r.body))[field];
      final text = cleanNotes('${body ?? ''}');
      return _notes[url] = text;
    } catch (_) {
      return null;
    }
  }
}

Map _decode(String s) {
  try {
    return (jsonDecode(s)) as Map;
  } catch (_) {
    return const {};
  }
}
