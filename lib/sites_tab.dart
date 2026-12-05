import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'core.dart';
import 'sb.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Websites shared by users (table `sites`) + the app-download counter switch.
//   siteConfig       { enabled, autoHideReports, maxPerUser }   (app_config)
//   downloadsConfig  { show }  one switch for the whole store    (app_config)
// Suspend / restore / delete go through the admin_site_action function, which
// also writes the audit log, so nothing here calls Db.audit.
// ─────────────────────────────────────────────────────────────────────────────

bool _on(Map<String, dynamic> m, String k, [bool d = true]) =>
    m[k] == null ? d : (m[k] != false && s(m[k]).toLowerCase() != 'false' && s(m[k]) != '0');

Future<Widget> sitesAdminTab(BuildContext c, VoidCallback rl) async {
  final cfg = await Db.map('siteConfig');
  final dl = await Db.map('downloadsConfig');

  List<Map<String, dynamic>> rows = [];
  String? err;
  final owners = <String, String>{};
  try {
    final r = await Sb.c.from('sites').select().order('created_at', ascending: false).limit(300);
    rows = [for (final x in r as List) Map<String, dynamic>.from(x as Map)];
    // Most reported / suspended first, then newest.
    rows.sort((a, b) {
      final sa = s(a['status']) == 'suspended' ? 1 : 0, sb = s(b['status']) == 'suspended' ? 1 : 0;
      if (sa != sb) return sb - sa;
      final ra = ni(a['report_count']), rb = ni(b['report_count']);
      if (ra != rb) return rb - ra;
      return s(b['created_at']).compareTo(s(a['created_at']));
    });
    final ids = {for (final x in rows) s(x['owner_uid'])}.where((e) => e.isNotEmpty).toList();
    if (ids.isNotEmpty) {
      final u = await Sb.c.from('users').select('uid,display_name,user_name,email').inFilter('uid', ids);
      for (final x in u as List) {
        final m = x as Map;
        final n = s(m['display_name']).isNotEmpty ? s(m['display_name']) : (s(m['user_name']).isNotEmpty ? s(m['user_name']) : s(m['email']));
        owners[s(m['uid'])] = n;
      }
    }
  } catch (e) {
    err = '$e';
  }

  Future<void> putCfg(String key, Map<String, Object?> patch, String what) => act(c, () async {
        await Db.upd(key, patch);
        await Db.audit('SITE_CONFIG', 'config', key, 'Websites', what);
      }, rl, 'Saved');

  Future<void> editNum(String k, String label, int def, int lo, int hi) async {
    final x = await editSheet(c, label, [F(k, label, 'num')], {k: cfg[k] ?? def});
    if (x != null && c.mounted) await putCfg('siteConfig', {k: ni(x[k]).clamp(lo, hi).toInt()}, '$k=${x[k]}');
  }

  Future<void> doAction(Map<String, dynamic> x, String action, String okText, {String reason = '', String? ask}) async {
    if (ask != null && !await confirm(c, ask, 'This cannot be undone.')) return;
    if (!c.mounted) return;
    await act(c, () async {
      await Sb.c.rpc('admin_site_action', params: {'p_id': s(x['id']), 'p_action': action, 'p_reason': reason});
    }, rl, okText);
  }

  Future<void> suspend(Map<String, dynamic> x) async {
    final r = await editSheet(c, 'Suspend "${s(x['title'])}"', const [F('reason', 'Reason (the owner sees this)', 'area')], {'reason': ''});
    if (r == null || !c.mounted) return;
    await doAction(x, 'suspend', 'Website suspended', reason: s(r['reason']));
  }

  final autoHide = cfg['autoHideReports'] == null ? 5 : ni(cfg['autoHideReports']);
  final maxPer = cfg['maxPerUser'] == null ? 5 : ni(cfg['maxPerUser']);
  final live = rows.where((x) => s(x['status']) == 'live').length;
  final sus = rows.length - live;

  Widget card(Map<String, dynamic> x) {
    final suspended = s(x['status']) == 'suspended';
    final reports = ni(x['report_count']);
    final owner = owners[s(x['owner_uid'])] ?? s(x['owner_uid']);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(s(x['title']), style: const TextStyle(fontWeight: FontWeight.w700))),
            if (suspended) tagChip('SUSPENDED', Colors.orange) else tagChip('LIVE', Colors.green),
            if (reports > 0) tagChip('$reports REPORT${reports == 1 ? '' : 'S'}', Colors.red),
          ]),
          const SizedBox(height: 2),
          SelectableText(s(x['url']), style: const TextStyle(fontSize: 12, color: Colors.blue)),
          const SizedBox(height: 2),
          Text('$owner · ${s(x['category'])} · ♥ ${ni(x['like_count'])} · ${ni(x['view_count'])} views · ${ni(x['open_count'])} opens',
              style: const TextStyle(fontSize: 12, color: Colors.grey)),
          if (s(x['description']).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(s(x['description']), style: const TextStyle(fontSize: 13))),
          if (suspended && s(x['suspension_reason']).isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: Colors.orange.withOpacity(.10), borderRadius: BorderRadius.circular(8)),
              child: Text('Reason: ${s(x['suspension_reason'])}', style: const TextStyle(fontSize: 12.5)),
            ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 4, children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.open_in_new, size: 16),
              label: const Text('Open'),
              onPressed: () async {
                final u = Uri.tryParse(s(x['url']));
                if (u != null) await launchUrl(u, mode: LaunchMode.externalApplication);
              },
            ),
            if (suspended)
              FilledButton.tonal(onPressed: () => doAction(x, 'restore', 'Website is live again'), child: const Text('Restore'))
            else
              FilledButton.tonal(onPressed: () => suspend(x), child: const Text('Suspend')),
            if (reports > 0) OutlinedButton(onPressed: () => doAction(x, 'clear_reports', 'Reports dismissed'), child: const Text('Dismiss reports')),
            OutlinedButton(
              style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
              onPressed: () => doAction(x, 'delete', 'Website deleted', ask: 'Delete this website?'),
              child: const Text('Delete'),
            ),
          ]),
        ]),
      ),
    );
  }

  return listPage([
    Card(
      color: Colors.blue.withOpacity(.08),
      child: const Padding(
        padding: EdgeInsets.all(12),
        child: Text(
          'Websites go live the moment a user shares them (https links only). You can suspend any website at any time: it disappears for everyone and its owner sees your reason. '
          'After enough reports from different people a website is hidden automatically until you look at it.',
          style: TextStyle(fontSize: 12.5, height: 1.4),
        ),
      ),
    ),
    const SizedBox(height: 8),
    Card(
      child: Column(children: [
        SwitchListTile(
          title: const Text('Allow sharing new websites'),
          subtitle: const Text('Off = nobody can add one; the existing ones stay visible'),
          value: _on(cfg, 'enabled'),
          onChanged: (v) => putCfg('siteConfig', {'enabled': v}, 'enabled=$v'),
        ),
        ListTile(
          title: const Text('Hide a website automatically after'),
          subtitle: Text(autoHide == 0 ? '0 · never' : '$autoHide report${autoHide == 1 ? '' : 's'} from different people'),
          trailing: const Icon(Icons.edit),
          onTap: () => editNum('autoHideReports', 'Reports before a website is hidden (0 = never, max 50)', 5, 0, 50),
        ),
        ListTile(
          title: const Text('Websites one person may share'),
          subtitle: Text('$maxPer'),
          trailing: const Icon(Icons.edit),
          onTap: () => editNum('maxPerUser', 'Websites per person (1 - 50)', 5, 1, 50),
        ),
      ]),
    ),
    const SizedBox(height: 8),
    Card(
      child: SwitchListTile(
        secondary: const Icon(Icons.download_rounded),
        title: const Text('Show download counts on app pages'),
        subtitle: const Text(
            'Counting always continues (one per person per app). This only hides or shows the number. A single app can also be hidden from its Edit form in Apps.'),
        value: _on(dl, 'show'),
        onChanged: (v) => putCfg('downloadsConfig', {'show': v}, 'show=$v'),
      ),
    ),
    const SizedBox(height: 12),
    Row(children: [
      const Expanded(child: Text('Shared websites', style: TextStyle(fontWeight: FontWeight.bold))),
      tagChip('$live LIVE', Colors.green),
      if (sus > 0) tagChip('$sus SUSPENDED', Colors.orange),
    ]),
    const Padding(padding: EdgeInsets.fromLTRB(0, 2, 0, 6), child: Text('Suspended and most reported first, then newest (latest 300).', style: TextStyle(fontSize: 12, color: Colors.grey))),
    if (err != null)
      Card(color: Colors.red.withOpacity(.08), child: Padding(padding: const EdgeInsets.all(12), child: Text('Could not load websites: $err', style: const TextStyle(fontSize: 12))))
    else if (rows.isEmpty)
      const Card(child: ListTile(leading: Icon(Icons.public), title: Text('No websites shared yet')))
    else
      ...rows.map(card),
  ]);
}
