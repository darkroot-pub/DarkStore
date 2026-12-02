import 'package:flutter/material.dart';

import 'core.dart';
import 'tabs.dart' show me;

const _addF = [
  F('pkg', 'Package name or store id (org.example.app, fdroid_org.example.app)'),
  F('name', 'Name (only for you, to recognise it later)'),
  F('source', 'Hide it in', 'select', ['all', 'orion', 'fdroid']),
];

String _clean(Object? v) => s(v).trim();

/// Apps that come from the OTHER sources (Orion, F-Droid):
///  * ads: switch rewarded ads ON per source (one ad unlocks one app; OFF = installs freely)
///  * hidden apps: take chosen apps out of the store (Home, lists, search, details, wishlist) in the Orion / F-Droid sections
/// Both are saved in app_config; the phones pick the change up live. DarkStore's own apps are not touched here.
Future<Widget> sourcesTab(BuildContext c, VoidCallback rl) async {
  final r = await Future.wait([Db.map('sourceBlocklist'), Db.map('adsConfig')]);
  final blockCfg = r[0];
  final ads = r[1];
  final raw = blockCfg['items'];
  final items = <Map<String, dynamic>>[
    if (raw is List)
      for (final i in raw)
        if (i is Map) {for (final e in i.entries) '${e.key}': e.value},
  ];
  final rewardedOn = ads['enabled'] != false;

  Future<void> setAds(String key, String label, bool v) => act(c, () async {
        await Db.upd('adsConfig', {key: v});
        await Db.audit('ADS_SOURCE', 'config', key, label, v ? 'on' : 'off');
      }, rl, v ? '$label: ads ON' : '$label: ads OFF');

  Future<void> save(List<Map<String, dynamic>> next, String what, String pkg, String name) => act(c, () async {
        await Db.upd('sourceBlocklist', {'items': next});
        await Db.audit('SOURCE_BLOCK', 'app', pkg, name.isEmpty ? pkg : name, what);
      }, rl, what == 'hide' ? 'Hidden' : 'Visible again');

  Widget adsTile(String key, String label, IconData icon) => SwitchListTile(
        secondary: Icon(icon),
        title: Text('Ads for $label apps'),
        subtitle: Text(
          ads[key] == true
              ? 'ON: one rewarded ad unlocks ONE $label app (it stays unlocked on that account).'
              : 'OFF: $label apps install freely.',
          style: const TextStyle(fontSize: 12),
        ),
        value: ads[key] == true,
        onChanged: (v) => setAds(key, label, v),
      );

  return listPage([
    const Padding(
      padding: EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Text('Apps from other sources (Orion, F-Droid)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
    ),
    Card(
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Row(children: [
            const Expanded(child: Text('Rewarded ads for these apps', style: TextStyle(fontWeight: FontWeight.bold))),
            tagChip(rewardedOn ? 'REWARDED ADS ON' : 'REWARDED ADS OFF', rewardedOn ? Colors.green : Colors.orange),
          ]),
        ),
        if (!rewardedOn)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 6, 16, 0),
            child: Text(
              'The main switch "Rewarded unlocks ON" (Ads tab > Rewarded ads settings) is OFF, so nothing is locked, whatever you pick below.',
              style: TextStyle(fontSize: 12, color: Colors.orange, height: 1.4),
            ),
          ),
        adsTile('orionAds', 'Orion', Icons.public_rounded),
        adsTile('fdroidAds', 'F-Droid', Icons.android_rounded),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Text(
            'Needs the notifier server v3.6 or newer (the server must know the new switches). Same Unity ads and the same daily limits as DarkStore apps. '
            'These apps have no "Reset" or "ask again after update": once unlocked they stay unlocked for that account.',
            style: TextStyle(fontSize: 12, color: Colors.grey, height: 1.4),
          ),
        ),
      ]),
    ),
    const SizedBox(height: 14),
    Row(children: [
      Expanded(child: Text('HIDDEN APPS (${items.length})', style: const TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.bold, letterSpacing: .4))),
      FilledButton.icon(
        icon: const Icon(Icons.visibility_off_rounded, size: 18),
        label: const Text('Hide an app'),
        onPressed: () async {
          final x = await editSheet(c, 'Hide an app from other sources', _addF, {'pkg': '', 'name': '', 'source': 'all'});
          if (x == null || !c.mounted) return;
          final pkg = _clean(x['pkg']);
          if (pkg.isEmpty) {
            toast(c, 'Write the package name first.');
            return;
          }
          final src = _clean(x['source']).isEmpty ? 'all' : _clean(x['source']);
          final key = pkg.toLowerCase();
          if (items.any((e) => _clean(e['pkg']).toLowerCase() == key && _clean(e['source']) == src)) {
            toast(c, 'That app is already in the list.');
            return;
          }
          await save([
            ...items,
            {'pkg': pkg, 'name': _clean(x['name']), 'source': src, 'addedAt': ms(), 'addedBy': me()},
          ], 'hide', pkg, _clean(x['name']));
        },
      ),
    ]),
    const Padding(
      padding: EdgeInsets.fromLTRB(4, 6, 4, 8),
      child: Text(
        'A hidden app disappears from Home, lists, search, the details page and people\'s wishlists, in the Orion and F-Droid sections. '
        'Use the package name (it is on the app\'s page in F-Droid, or in the app details). A store id like fdroid_org.example.app hides exactly that one. '
        'Phones that are online update within a minute; offline phones keep the last list they saw.',
        style: TextStyle(fontSize: 12, color: Colors.grey, height: 1.4),
      ),
    ),
    if (items.isEmpty)
      const Padding(padding: EdgeInsets.all(16), child: Center(child: Text('No hidden apps.', style: TextStyle(color: Colors.grey))))
    else
      Card(
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.visibility_off_rounded),
              title: Text(_clean(items[i]['name']).isEmpty ? _clean(items[i]['pkg']) : _clean(items[i]['name']), maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text('${_clean(items[i]['pkg'])}  ·  ${_clean(items[i]['source']).isEmpty ? 'all' : _clean(items[i]['source'])}', style: const TextStyle(fontSize: 11.5)),
              trailing: IconButton(
                tooltip: 'Show this app again',
                icon: const Icon(Icons.visibility_rounded),
                onPressed: () async {
                  final it = items[i];
                  if (!await confirm(c, 'Show this app again?', '${_clean(it['name']).isEmpty ? _clean(it['pkg']) : _clean(it['name'])} will appear again in the store.') || !c.mounted) return;
                  await save([for (var j = 0; j < items.length; j++) if (j != i) items[j]], 'show', _clean(it['pkg']), _clean(it['name']));
                },
              ),
            ),
          ],
        ]),
      ),
  ]);
}
