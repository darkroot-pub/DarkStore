import 'package:flutter/material.dart';
import 'core.dart';
import 'tabs.dart';

const _globalF = [
  F('enabled', 'Rewarded unlocks ON', 'bool'),
  F('unityGameId', 'Unity Game ID'),
  F('rewardedPlacementId', 'Rewarded placement id (e.g. BP_Rewarded_Android)'),
  F('defaultAppsPerReward', 'Default apps per reward', 'num'),
  F('requireS2S', 'Require Unity server-to-server verification (keep ON)', 'bool'),
  F('testMode', 'Unity test mode', 'bool'),
  F('orionAds', 'Ads for Orion (open-source) apps', 'bool'),
  F('fdroidAds', 'Ads for F-Droid apps', 'bool'),
];
const _appF = [
  F('adsEnabled', 'Ads ON (app must be unlocked)', 'bool'),
  F('availableForInstall', 'Available for installation', 'bool'),
  F('unlockableByRewardedAd', 'Can be unlocked by rewarded ad', 'bool'),
  F('appsPerReward', 'Apps unlocked per completed ad (1-10)', 'num'),
  F('relockOnUpdate', 'Ask for an ad again after each update (new version)', 'bool'),
];

/// Calls a server route (the server does the real work with its own key), shows its answer and refreshes the tab.
Future<void> _server(BuildContext c, VoidCallback rl, String path, Map<String, dynamic> body, String Function(Map<String, dynamic>) done,
    {required String audit, String target = '', String name = '', String details = ''}) async {
  if (viewOnly.value) {
    toast(c, viewOnlyMsg);
    return;
  }
  final r = await Api.call(path, body: body);
  if (!c.mounted) return;
  if (r == null) {
    toast(c, 'The server did not answer. Check the Server tab.');
    return;
  }
  if (r['ok'] != true) {
    toast(c, s(r['message']).isEmpty ? 'Failed' : s(r['message']));
    return;
  }
  await Db.audit(audit, 'ads', target, name, details);
  if (c.mounted) toast(c, done(r));
  rl();
}

Future<void> _resetEveryone(BuildContext c, VoidCallback rl) async {
  if (!await confirm(c, 'Reset ads for EVERYONE?', 'Everybody who unlocked an app that has Ads ON must watch an ad again to install it. Their old unlocks stay as history.') || !c.mounted) return;
  await _server(c, rl, '/admin/ads/reset', {'scope': 'all'}, (r) => 'Done: ${r['apps']} apps reset, ${r['peopleMustWatchAgain']} unlocks must be watched again', audit: 'ADS_RESET', name: 'all apps', details: 'scope=all');
}

Future<void> _resetApp(BuildContext c, VoidCallback rl, String id, String name) async {
  if (!await confirm(c, 'Reset ads for $name?', 'Everybody must watch one ad again to install it. Other apps are not affected.') || !c.mounted) return;
  await _server(c, rl, '/admin/ads/reset', {'scope': 'app', 'appId': id}, (r) => '${r['peopleMustWatchAgain']} people must watch again', audit: 'ADS_RESET', target: id, name: name, details: 'scope=app');
}

/// Rewarded-ad control: global config, per-app Ads ON/OFF, real (verified) stats and history.
Future<Widget> adsTab(BuildContext c, VoidCallback rl) async {
  final r = await Future.wait([Db.list('apps'), Db.map('appAds'), Db.map('adsConfig'), Db.map('unityAdsConfig'), Api.call('/admin/ads/stats')]);
  final apps = r[0] as List<Map<String, dynamic>>;
  final ads = r[1] as Map<String, dynamic>;
  final g = r[2] as Map<String, dynamic>;
  final banner = r[3] as Map<String, dynamic>;
  final st = r[4] as Map<String, dynamic>?;
  apps.sort((a, b) => s(a['name']).toLowerCase().compareTo(s(b['name']).toLowerCase()));

  Future<void> save(String id, String name, Map<String, Object?> v) => act(c, () async {
        await Db.upd('appAds/$id', {...v, 'updatedAt': ms(), 'updatedBy': me()});
        await Db.audit('APP_ADS', 'app', id, name, v.entries.map((e) => '${e.key}=${e.value}').join(' '));
      }, rl, 'Saved');

  Widget stat(String a, Object? b) => SizedBox(width: 112, child: Card(child: Padding(padding: const EdgeInsets.all(10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${b ?? '-'}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)), Text(a, style: const TextStyle(fontSize: 10, color: Colors.grey))]))));

  final header = <Widget>[
    Card(child: Column(children: [
      ListTile(
        title: Text('Rewarded unlocks ${bo(g['enabled'] ?? true) ? 'ON' : 'OFF'}'),
        subtitle: Text('Game ${g['unityGameId'] ?? '800408578'} · placement ${g['rewardedPlacementId'] ?? 'BP_Rewarded_Android'} · ${g['defaultAppsPerReward'] ?? 3} apps per ad · S2S ${g['requireS2S'] == false ? 'OFF (insecure)' : 'required'}'),
        trailing: const Icon(Icons.edit),
        onTap: () async {
          final x = await editSheet(c, 'Rewarded ads settings', _globalF, {'enabled': true, 'unityGameId': '800408578', 'rewardedPlacementId': 'BP_Rewarded_Android', 'defaultAppsPerReward': 3, 'requireS2S': true, ...g});
          if (x != null && c.mounted) act(c, () async { await Db.upd('adsConfig', only(x, _globalF)); await Db.audit('ADS_CONFIG', 'config', 'adsConfig', 'Rewarded ads'); }, rl, 'Saved');
        },
      ),
      SwitchListTile(title: const Text('Home banner (Unity BP_Banner_Android)'), value: bo(banner['enabled']), onChanged: (v) => act(c, () async { await Db.upd('unityAdsConfig', {'enabled': v}); await Db.audit('ADS', 'config', 'unityAdsConfig', 'Banner', 'enabled=$v'); }, rl)),
    ])),
    Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Update & reset rules', style: TextStyle(fontWeight: FontWeight.bold)),
      const SizedBox(height: 4),
      const Text('An app with Ads ON asks for one ad. By default people watch once and the app stays unlocked. '
          '"Ask again after updates" asks again when the app gets a new version (set it per app below, or for all at once). '
          '"Reset" makes people watch again; old unlocks are kept as history, they just stop counting.', style: TextStyle(fontSize: 12, color: Colors.grey)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 6, children: [
        OutlinedButton.icon(
          icon: const Icon(Icons.system_update_alt, size: 18),
          label: const Text('Ask again after updates: ALL ON'),
          onPressed: () => _server(c, rl, '/admin/ads/relock_all', {'on': true}, (r) => 'ON for ${r['apps']} apps', audit: 'ADS_RELOCK', name: 'all apps', details: 'on'),
        ),
        OutlinedButton(
          onPressed: () => _server(c, rl, '/admin/ads/relock_all', {'on': false}, (r) => 'OFF for ${r['apps']} apps', audit: 'ADS_RELOCK', name: 'all apps', details: 'off'),
          child: const Text('ALL OFF'),
        ),
        OutlinedButton.icon(icon: const Icon(Icons.restart_alt, size: 18), label: const Text('Reset ads for EVERYONE'), onPressed: () => _resetEveryone(c, rl)),
        OutlinedButton.icon(
          icon: const Icon(Icons.person_search, size: 18),
          label: const Text('Check / reset one person'),
          onPressed: () => showModalBottomSheet(context: c, isScrollControlled: true, useSafeArea: true, builder: (_) => _UserAdsSheet(rl)),
        ),
      ]),
    ]))),
    const Padding(padding: EdgeInsets.fromLTRB(4, 8, 4, 4), child: Text('Verified events only (server records)', style: TextStyle(fontWeight: FontWeight.bold))),
    if (st == null || st['ok'] != true)
      const Text('Stats unavailable — check the Server tab.')
    else
      Wrap(spacing: 6, runSpacing: 6, children: [
        stat('Reward attempts', st['started']), stat('Ads shown', st['shown']), stat('Completed (app-reported)', st['completedClientReported']),
        stat('Verified by Unity', st['verified']), stat('Rewards granted', st['granted']), stat('Verify failures', st['verificationFailures']),
        stat('Total unlocks', st['totalUnlocks']), stat('Users', st['usersUnlocking']),
      ]),
    TextButton.icon(
      icon: const Icon(Icons.history),
      label: const Text('Reward history'),
      onPressed: () async {
        final h = await Api.call('/admin/ads/history', body: {'limit': 100});
        if (!c.mounted) return;
        final items = (h?['items'] as List?) ?? [];
        showModalBottomSheet(context: c, isScrollControlled: true, useSafeArea: true, builder: (_) => ListView(padding: const EdgeInsets.all(12), children: [
          Text('Reward history', style: Theme.of(c).textTheme.titleMedium),
          if (items.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('No rewards yet.')),
          for (final i in items)
            ListTile(dense: true, title: Text('${i['status']} · ${i['user']}'), subtitle: Text('${when(i['createdAt'])} · ${i['verification']} · unlocked ${(i['unlockedAppIds'] as List?)?.length ?? 0}')),
        ]));
      },
    ),
    const Divider(),
    const Padding(padding: EdgeInsets.all(4), child: Text('Per-app ads control', style: TextStyle(fontWeight: FontWeight.bold))),
  ];

  return Searchable(apps, (x) => '${x['name']} ${x['id']}', (x) {
    final a = (ads[x['id']] as Map?)?.cast<String, dynamic>() ?? const <String, dynamic>{};
    final on = bo(a['adsEnabled']);
    final per = (st?['perApp'] as Map?)?['${x['id']}'] ?? 0;
    final again = (st?['needAgain'] as Map?)?['${x['id']}'] ?? 0;
    return Card(
      child: ListTile(
        leading: netImg(s(x['logo'])),
        title: Text(s(x['name'])),
        subtitle: Wrap(children: [
          Text('id ${x['id']}  ', style: const TextStyle(fontSize: 11)),
          tagChip(on ? 'ADS ON' : 'ADS OFF', on ? Colors.orange : Colors.green),
          if (a['availableForInstall'] == false) tagChip('UNAVAILABLE', Colors.red),
          if (on && a['unlockableByRewardedAd'] == false) tagChip('NOT UNLOCKABLE', Colors.red),
          if (on) tagChip('${a['appsPerReward'] ?? 3}/ad', Colors.blue),
          if (per != 0) tagChip('$per unlocks', Colors.purple),
          if (on && bo(a['relockOnUpdate'])) tagChip('ASKS AGAIN ON UPDATE', Colors.indigo),
          if (again != 0) tagChip('$again must watch again', Colors.deepOrange),
          if (ni(a['resetAt']) != 0) tagChip('reset ${when(a['resetAt'])}', Colors.grey),
          if (on)
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: ActionChip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.restart_alt, size: 16),
                label: const Text('Reset for everyone', style: TextStyle(fontSize: 11)),
                onPressed: () => _resetApp(c, rl, s(x['id']), s(x['name'])),
              ),
            ),
        ]),
        trailing: Switch(value: on, onChanged: (v) => save(s(x['id']), s(x['name']), {'adsEnabled': v, 'availableForInstall': a['availableForInstall'] ?? true, 'unlockableByRewardedAd': a['unlockableByRewardedAd'] ?? true, 'appsPerReward': a['appsPerReward'] ?? 3})),
        onTap: () async {
          final v = await editSheet(c, s(x['name']), _appF, {'adsEnabled': false, 'availableForInstall': true, 'unlockableByRewardedAd': true, 'appsPerReward': 3, 'relockOnUpdate': false, ...a});
          if (v != null && c.mounted) save(s(x['id']), s(x['name']), only(v, _appF));
        },
      ),
    );
  }, header: header);
}

/// Look one person up by email: which Ads-ON apps are unlocked for them (and which they must watch again), reset one or all.
class _UserAdsSheet extends StatefulWidget {
  final VoidCallback reload;
  const _UserAdsSheet(this.reload);

  @override
  State<_UserAdsSheet> createState() => _UserAdsSheetState();
}

class _UserAdsSheetState extends State<_UserAdsSheet> {
  final _email = TextEditingController();
  Map<String, dynamic>? _u;
  String _msg = '';
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _look() async {
    setState(() {
      _busy = true;
      _msg = '';
    });
    final r = await Api.call('/admin/ads/user', body: {'email': _email.text.trim()});
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (r == null) {
        _u = null;
        _msg = 'The server did not answer. Check the Server tab.';
      } else if (r['ok'] != true) {
        _u = null;
        _msg = s(r['message']);
      } else {
        _u = r;
      }
    });
  }

  Future<void> _reset({String appId = ''}) async {
    final u = _u;
    if (u == null) return;
    if (viewOnly.value) {
      toast(context, viewOnlyMsg);
      return;
    }
    final who = s(u['email']);
    final ok = await confirm(context, appId.isEmpty ? 'Reset all unlocks of $who?' : 'Reset this unlock for $who?',
        'They will have to watch an ad again to install ${appId.isEmpty ? 'those apps' : 'this app'}.');
    if (!ok || !mounted) return;
    final r = await Api.call('/admin/ads/reset', body: {'scope': 'user', 'uid': u['uid'], if (appId.isNotEmpty) 'appId': appId});
    if (!mounted) return;
    if (r == null || r['ok'] != true) {
      toast(context, r == null ? 'The server did not answer.' : s(r['message']));
      return;
    }
    await Db.audit('ADS_RESET', 'user', s(u['uid']), who, appId.isEmpty ? 'all apps' : appId);
    widget.reload();
    if (!mounted) return;
    toast(context, 'Removed ${r['removed']} unlock(s)');
    await _look();
  }

  @override
  Widget build(BuildContext context) {
    final items = ((_u?['items'] as List?) ?? const []).cast<Map>();
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('Check / reset one person', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'Their account email', border: OutlineInputBorder(), isDense: true),
            onSubmitted: (_) => _look(),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _busy ? null : _look,
            icon: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.search),
            label: const Text('Check'),
          ),
          if (_msg.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_msg, style: const TextStyle(color: Colors.red))),
          if (_u != null) ...[
            const Divider(height: 24),
            Text('${s(_u!['email'])}${s(_u!['name']).isEmpty ? '' : '  ·  ${s(_u!['name'])}'}', style: const TextStyle(fontWeight: FontWeight.bold)),
            if (items.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('No unlocked apps for this person.')),
            for (final i in items)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(s(i['name'])),
                subtitle: Text(i['valid'] == true ? 'Unlocked' : 'Must watch an ad again (reset or new version)'),
                leading: Icon(i['valid'] == true ? Icons.lock_open : Icons.lock, color: i['valid'] == true ? Colors.green : Colors.orange),
                trailing: TextButton(onPressed: () => _reset(appId: s(i['appId'])), child: const Text('Reset')),
              ),
            if (items.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: OutlinedButton.icon(onPressed: _reset, icon: const Icon(Icons.restart_alt), label: const Text('Reset all of this person')),
              ),
          ],
        ]),
      ),
    );
  }
}
