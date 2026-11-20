import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/state/perf_settings.dart';
import '../core/utils/game_categories.dart';
import '../data/models/app_model.dart';
import '../features/orion/presentation/widgets/orion_motion.dart'
    show SpringTap, orionTonal;
import '../features/orion/presentation/widgets/orion_sections.dart'
    show OrionSectionTitle;
import '../theme/palette.dart';
import 'app_icon.dart';
import 'category_shelves.dart' show ShelfData, showShelfSheet;

class _Def {
  final String id, title, description;
  final String? badge;
  final List<String> keys;
  final bool games;
  final bool picks;
  const _Def(this.id, this.title, this.description,
      {this.badge, this.keys = const [], this.games = false, this.picks = false});
}

// Keywords are matched against "category name package" in lower case.
const List<_Def> _defs = [
  _Def('picks', 'DarkStore Picks', 'Hand-picked apps from DarkStore.',
      badge: 'DarkStore', picks: true),
  _Def('privacy', 'Privacy Shield', 'VPN, firewall, DNS and tracker blockers.',
      badge: 'Privacy',
      keys: ['privacy', 'vpn', 'firewall', 'tracker', 'adblock', 'dns', 'tor browser', 'orbot', 'netguard']),
  _Def('degoogle', 'De-Google', 'Privacy-focused alternatives to stay independent.',
      keys: ['fossify', 'simple ', 'aurora', 'newpipe', 'organic maps', 'fennec', 'k-9', 'seedvault', 'librera', 'lawnchair']),
  _Def('browsers', 'Browse Freely', 'Fast browsers with or without the tracking.',
      badge: 'Hot',
      keys: ['browser', 'firefox', 'brave', 'chromium', 'vanadium', 'duckduckgo', 'fennec', 'bromite']),
  _Def('messaging', 'Chat & Calls', 'Messengers, dialers and mail in one place.',
      keys: ['messag', 'chat', 'telegram', 'signal', 'matrix', 'element', 'dialer', 'sms', 'mail', 'conversations']),
  _Def('video', 'Watch & Stream', 'Video players and streaming clients.',
      keys: ['video', 'player', 'vlc', 'stream', 'kodi', 'newpipe', 'movie', 'mpv', 'iptv']),
  _Def('music', 'Music Lovers', 'Players, radios and podcasts.',
      keys: ['music', 'audio', 'podcast', 'radio', 'song', 'spotify', 'tuner']),
  _Def('photo', 'Photo & Camera', 'Cameras, galleries and editors.',
      keys: ['camera', 'gallery', 'photo', 'image', 'scanner', 'screenshot', 'paint', 'draw']),
  _Def('productivity', 'Get Things Done', 'Notes, tasks, calendars and documents.',
      keys: ['note', 'todo', 'task', 'calendar', 'office', 'pdf', 'document', 'markdown', 'reminder', 'writer']),
  _Def('security', 'Passwords & 2FA', 'Vaults and authenticators for your accounts.',
      badge: 'Security',
      keys: ['authenticator', 'otp', '2fa', 'password', 'vault', 'keepass', 'bitwarden', 'passkey', 'encrypt']),
  _Def('dev', 'Developer Toolbox', 'Terminals, editors, Git and debugging tools.',
      keys: ['termux', 'terminal', 'github', 'gitlab', 'ssh', 'code editor', 'vscode', 'editor', 'adb', 'development', 'developer', 'shizuku']),
  _Def('custom', 'Make It Yours', 'Launchers, icon packs, widgets and themes.',
      keys: ['launcher', 'widget', 'icon pack', 'theme', 'wallpaper', 'customiz', 'theming', 'lawnchair']),
  _Def('games', 'Games for Everyone', 'Puzzles, arcade and classics.',
      badge: 'Fun', games: true),
  _Def('maps', 'Maps & Travel', 'Offline maps, navigation and transit.',
      keys: ['maps', 'navigation', 'gps', 'transit', 'travel', 'osm', 'compass', 'weather']),
  _Def('money', 'Money & Finance', 'Budgets, wallets and expense trackers.',
      keys: ['money', 'finance', 'wallet', 'budget', 'expense', 'bank', 'crypto', 'currency']),
  _Def('learn', 'Learn & Study', 'Languages, flashcards and science.',
      keys: ['education', 'learn', 'dictionary', 'language', 'study', 'science', 'anki', 'flashcard', 'quiz']),
  _Def('health', 'Health & Fitness', 'Workouts, steps and mindfulness.',
      keys: ['health', 'fitness', 'workout', 'pedometer', 'running', 'sport', 'meditat', 'sleep', 'yoga']),
  _Def('files', 'Files & Storage', 'File managers, archives, backup and sync.',
      keys: ['file manager', 'files', 'archive', 'zip', 'storage', 'backup', 'sync', 'cleaner', 'explorer']),
  _Def('download', 'Downloaders', 'Torrents, video and file downloaders.',
      keys: ['download', 'torrent', 'youtube', 'yt-dlp', 'aria2', 'transmission']),
  _Def('reading', 'Read & Write', 'E-books, comics, news and RSS readers.',
      keys: ['ebook', 'reader', 'books', 'comic', 'news', 'rss', 'epub', 'manga']),
  _Def('system', 'System Boosters', 'Monitors, battery, root and system tweaks.',
      badge: 'Pro',
      keys: ['system', 'battery', 'monitor', 'cpu', 'ram ', 'root', 'magisk', 'booster', 'tweak']),
];

class BundleData {
  final String id, title, description;
  final String? badge;
  final int seedValue; // (an int so the object can cross isolates)
  final List<AppModel> cover; // four icons on the card
  final List<AppModel> full; // DarkStore -> Orion -> F-Droid (empty when paged by the worker)

  /// Set when the full list lives in the catalogue worker (see [ShelfData.listKey]).
  final String? listKey;
  final int fullCount;
  BundleData(this.id, this.title, this.description, this.badge, Color seed,
      this.cover, this.full,
      {this.listKey, this.fullCount = -1})
      : seedValue = seed.value;

  Color get seed => Color(seedValue);
  int get count => fullCount >= 0 ? fullCount : full.length;
}

/// Up to [max] curated bundles over ALL sources (needs [minApps] apps each).
/// Order inside a bundle is DarkStore first, then Orion, then F-Droid.
List<BundleData> buildBundles({
  required List<AppModel> ds,
  required List<AppModel> orion,
  required List<AppModel> fd,
  int max = 20,
  int minApps = 4,
}) {
  final hay = <String, String>{};
  String h(AppModel a) => hay[a.id] ??=
      '${a.category} ${a.name} ${a.packageName}'.toLowerCase();

  final out = <BundleData>[];
  final coverUsed = <String>{};
  for (final d in _defs) {
    if (out.length >= max) break;
    final found = <AppModel>[];
    if (d.picks) {
      final picks = ds.where((a) => a.isFeatured || a.isPopular).toList();
      found.addAll((picks.length >= minApps ? picks : ds).take(12));
    } else {
      for (final list in [ds, orion, fd]) {
        for (final a in list) {
          if (found.length >= 40) break;
          final ok = d.games
              ? isGameCategory(a.category)
              : d.keys.any((k) => h(a).contains(k));
          if (ok) found.add(a);
        }
      }
    }
    if (found.length < minApps) continue;
    final withIcon = found.where((a) => a.logo.isNotEmpty).toList();
    final fresh = withIcon.where((a) => !coverUsed.contains(a.id)).toList();
    final cover = [...fresh, ...withIcon.where((a) => coverUsed.contains(a.id))]
        .take(4)
        .toList();
    if (cover.isEmpty) continue;
    coverUsed.addAll(cover.map((a) => a.id));
    final seed = HSLColor.fromAHSL(1, (out.length * 47.0 + 190) % 360, .6, .55).toColor();
    out.add(BundleData(d.id, d.title, d.description, d.badge, seed, cover, found));
  }
  return out;
}

/// Same as [buildBundles] but yields between bundles so it never blocks a frame.
Future<List<BundleData>> buildBundlesAsync({
  required List<AppModel> ds,
  required List<AppModel> orion,
  required List<AppModel> fd,
  int max = 20,
  int minApps = 4,
}) async {
  final hay = <String, String>{};
  String h(AppModel a) => hay[a.id] ??=
      '${a.category} ${a.name} ${a.packageName}'.toLowerCase();

  final out = <BundleData>[];
  final coverUsed = <String>{};
  for (final d in _defs) {
    if (out.length >= max) break;
    await Future<void>.delayed(Duration.zero); // one bundle (~66k checks) per slice
    final found = <AppModel>[];
    if (d.picks) {
      final picks = ds.where((a) => a.isFeatured || a.isPopular).toList();
      found.addAll((picks.length >= minApps ? picks : ds).take(12));
    } else {
      for (final list in [ds, orion, fd]) {
        for (final a in list) {
          if (found.length >= 40) break;
          final ok = d.games
              ? isGameCategory(a.category)
              : d.keys.any((k) => h(a).contains(k));
          if (ok) found.add(a);
        }
      }
    }
    if (found.length < minApps) continue;
    final withIcon = found.where((a) => a.logo.isNotEmpty).toList();
    final fresh = withIcon.where((a) => !coverUsed.contains(a.id)).toList();
    final cover = [...fresh, ...withIcon.where((a) => coverUsed.contains(a.id))]
        .take(4)
        .toList();
    if (cover.isEmpty) continue;
    coverUsed.addAll(cover.map((a) => a.id));
    final seed = HSLColor.fromAHSL(1, (out.length * 47.0 + 190) % 360, .6, .55).toColor();
    out.add(BundleData(d.id, d.title, d.description, d.badge, seed, cover, found));
  }
  return out;
}

/// "Recommended App Bundles": rounded tiles with four fanned icons, tap for
/// the full list in a bottom sheet.
class AppBundlesSection extends StatelessWidget {
  final List<BundleData> bundles;
  const AppBundlesSection({super.key, required this.bundles});

  @override
  Widget build(BuildContext context) {
    if (bundles.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const OrionSectionTitle('Recommended App Bundles',
            subtitle: 'Collections of curated apps for your workflow'),
        SizedBox(
          height: 236,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            cacheExtent: PerfSettings.listExtent(400),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: bundles.length,
            itemBuilder: (ctx, i) => _BundleCard(
              b: bundles[i],
              onTap: () => showShelfSheet(
                ctx,
                ShelfData('bundle-${bundles[i].id}', bundles[i].title, const [],
                    bundles[i].full,
                    subtitle: bundles[i].description,
                    listKey: bundles[i].listKey,
                    fullCount: bundles[i].fullCount),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _BundleCard extends StatelessWidget {
  final BundleData b;
  final VoidCallback onTap;
  const _BundleCard({required this.b, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final (bg, _) = orionTonal(b.seed);
    return SizedBox(
      width: 164,
      child: SpringTap(
        radius: BorderRadius.circular(28),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 156,
              height: 156,
              decoration:
                  BoxDecoration(color: bg, borderRadius: BorderRadius.circular(40)),
              child: Stack(children: [
                Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    for (var r = 0; r < 2; r++)
                      Padding(
                        padding: EdgeInsets.only(top: r == 0 ? 0 : 10),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          for (var k = 0; k < 2; k++)
                            if (r * 2 + k < b.cover.length)
                              Padding(
                                padding: EdgeInsets.only(left: k == 0 ? 0 : 10),
                                child: Transform.rotate(
                                  angle: _fan(r * 2 + k) * math.pi / 180,
                                  child: AppIcon(
                                      url: b.cover[r * 2 + k].logo,
                                      size: 54,
                                      radius: 14,
                                      name: b.cover[r * 2 + k].name),
                                ),
                              ),
                        ]),
                      ),
                  ]),
                ),
                if (b.badge != null)
                  Positioned(
                    top: 12,
                    right: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                          color: Pal.accent, borderRadius: BorderRadius.circular(10)),
                      child: Text(b.badge!,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w800)),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: SizedBox(
                height: 38,
                child: Text(b.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: Pal.ink, fontSize: 14, fontWeight: FontWeight.w800)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text('${b.count} apps',
                  style: TextStyle(color: Pal.sub, fontSize: 12)),
            ),
          ]),
        ),
      ),
    );
  }

  static double _fan(int i) => const [-6.0, 5.0, 3.0, -4.0][i % 4];
}
