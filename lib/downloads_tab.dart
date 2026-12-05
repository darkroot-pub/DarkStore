import 'package:flutter/material.dart';
import 'core.dart';
import 'sb.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Download counts shown on app pages.
//   downloadsConfig { show }   one switch for EVERY app (app_config)
//   apps.show_downloads        optional switch per app (apps table)
// Counting never stops: the numbers keep growing while the display is off, so
// turning it back on shows the real totals.
// ─────────────────────────────────────────────────────────────────────────────

bool _flag(dynamic v, [bool d = true]) =>
    v == null ? d : (v != false && s(v).toLowerCase() != 'false' && s(v) != '0');

String _n(int n) {
  if (n < 1000) return '$n';
  if (n < 1000000) return '${(n / 1000).toStringAsFixed(n < 10000 ? 1 : 0)}K';
  return '${(n / 1000000).toStringAsFixed(1)}M';
}

Future<Widget> downloadsAdminTab(BuildContext c, VoidCallback rl) async {
  final cfg = await Db.map('downloadsConfig');
  final showAll = _flag(cfg['show']);

  List<Map<String, dynamic>> apps = [];
  String? err;
  try {
    final r = await Sb.c
        .from('apps_public')
        .select('id,name,logo,download_count,show_downloads,is_approved')
        .eq('is_approved', true)
        .order('download_count', ascending: false)
        .limit(500);
    apps = [for (final x in r as List) Map<String, dynamic>.from(x as Map)];
  } catch (e) {
    err = '$e';
  }

  final total = apps.fold<int>(0, (a, x) => a + ni(x['download_count']));
  final counted = apps.where((x) => ni(x['download_count']) > 0).length;
  final hiddenOwn = apps.where((x) => !_flag(x['show_downloads'])).length;

  Future<void> setAll(bool v) => act(c, () async {
        await Db.upd('downloadsConfig', {'show': v});
        await Db.audit('DOWNLOADS_VISIBILITY', 'config', 'downloadsConfig', 'Download counts', v ? 'shown on all apps' : 'hidden on all apps');
      }, rl, v ? 'Download counts are visible again' : 'Download counts are hidden on all apps');

  Future<void> setOne(Map<String, dynamic> a, bool v) => act(c, () async {
        await Sb.c.from('apps').update({'show_downloads': v}).eq('id', s(a['id']));
        await Db.audit('APP_DOWNLOADS_VISIBILITY', 'app', s(a['id']), s(a['name']), v ? 'shown' : 'hidden');
      }, rl, v ? '${s(a['name'])}: shown' : '${s(a['name'])}: hidden');

  Widget stat(String big, String small, IconData i) => Expanded(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
            child: Column(children: [
              Icon(i, size: 20, color: Colors.blue),
              const SizedBox(height: 6),
              Text(big, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              Text(small, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5, color: Colors.grey)),
            ]),
          ),
        ),
      );

  return listPage([
    Card(
      color: showAll ? Colors.green.withOpacity(.08) : Colors.orange.withOpacity(.10),
      child: SwitchListTile(
        secondary: Icon(showAll ? Icons.visibility_rounded : Icons.visibility_off_rounded, color: showAll ? Colors.green : Colors.orange),
        title: const Text('Show download counts on all apps', style: TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(showAll
            ? 'On: people see "1.2K downloads" on every app page that has downloads.'
            : 'Off: no app page shows a download number. Counting continues in the background.'),
        value: showAll,
        onChanged: setAll,
      ),
    ),
    const SizedBox(height: 4),
    Row(children: [
      stat(_n(total), 'downloads counted', Icons.download_rounded),
      stat('$counted', 'apps with downloads', Icons.apps_rounded),
      stat('$hiddenOwn', 'hidden one by one', Icons.visibility_off_outlined),
    ]),
    const Padding(
      padding: EdgeInsets.fromLTRB(4, 4, 4, 8),
      child: Text(
        'A download is counted when it finishes, once per person per app. Updates and repeat downloads do not add to it. '
        'F-Droid and Orion apps are not counted.',
        style: TextStyle(fontSize: 12, color: Colors.grey, height: 1.4),
      ),
    ),
    const SizedBox(height: 4),
    const Text('Per app', style: TextStyle(fontWeight: FontWeight.bold)),
    Padding(
      padding: const EdgeInsets.fromLTRB(0, 2, 0, 6),
      child: Text(
        showAll ? 'Hide the number on a single app. Most downloaded first.' : 'The store-wide switch above is off, so these only matter when you turn it back on.',
        style: const TextStyle(fontSize: 12, color: Colors.grey),
      ),
    ),
    if (err != null)
      Card(color: Colors.red.withOpacity(.08), child: Padding(padding: const EdgeInsets.all(12), child: Text('Could not load apps: $err', style: const TextStyle(fontSize: 12))))
    else if (apps.isEmpty)
      const Card(child: ListTile(leading: Icon(Icons.apps_rounded), title: Text('No approved apps yet')))
    else
      Card(
        child: Column(children: [
          for (final a in apps)
            SwitchListTile(
              dense: true,
              secondary: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: s(a['logo']).isEmpty
                    ? const SizedBox(width: 36, height: 36, child: Icon(Icons.android_rounded))
                    : Image.network(s(a['logo']), width: 36, height: 36, fit: BoxFit.cover, cacheWidth: 72,
                        errorBuilder: (_, __, ___) => const SizedBox(width: 36, height: 36, child: Icon(Icons.android_rounded))),
              ),
              title: Text(s(a['name']), maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text('${_n(ni(a['download_count']))} downloads'),
              value: _flag(a['show_downloads']),
              onChanged: (v) => setOne(a, v),
            ),
        ]),
      ),
  ]);
}
