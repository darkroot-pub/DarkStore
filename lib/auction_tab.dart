import 'package:flutter/material.dart';
import 'core.dart';
import 'sb.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  Banner auction. Developers watch ads -> earn points -> bid; the highest bid of a round wins the Home banner.
//  * The PAGE the developers see (texts, steps, demo pictures) is written here: one row in `app_config`,
//    key `auctionConfig`, read live by the store app.
//  * Rounds, bids, banner approvals and points are handled by the notifier server (/admin/auction/*).
// ─────────────────────────────────────────────────────────────────────────────

const _acFields = [
  F('enabled', 'Auction ON (turns the whole feature on or off)', 'bool'),
  F('autoRounds', 'Start the next round automatically when one ends', 'bool'),
  F('title', 'Page title'),
  F('intro', 'Intro text at the top of the page', 'area'),
  F('roundDays', 'Round length in days (1-60)', 'num'),
  F('showDays', 'How many days a winning banner is shown (1-60)', 'num'),
  F('slots', 'Banner winners per round (1-5)', 'num'),
  F('minAds', 'Ads a developer must watch per round before bidding (5 or more)', 'num'),
  F('pointsPerAd', 'Points for each watched ad', 'num'),
  F('minBid', 'Minimum first bid (points)', 'num'),
  F('bidStep', 'Minimum raise of an existing bid (points)', 'num'),
  F('maxAdsPerDay', 'Ads one account can watch per day', 'num'),
  F('adGapSeconds', 'Seconds an account must wait between two ads', 'num'),
  F('submitHours', 'Hours a winner has to upload the banner picture', 'num'),
  F('showHall', 'Show "Recent winners" on the page', 'bool'),
  F('bannerSize', 'Banner picture size tip shown to winners'),
  F('rules', 'Extra rules / notes (optional)', 'area'),
];

const _acDefaults = <String, dynamic>{
  'enabled': true,
  'autoRounds': true,
  'title': 'Banner auction',
  'intro': 'Win the main banner on the DarkStore home page for your app. Watch ads to earn points, bid your points, and the highest bid wins.',
  'roundDays': 7,
  'showDays': 7,
  'slots': 1,
  'minAds': 5,
  'pointsPerAd': 10,
  'minBid': 50,
  'bidStep': 10,
  'maxAdsPerDay': 30,
  'adGapSeconds': 25,
  'submitHours': 48,
  'showHall': true,
  'bannerSize': '1600 x 850 px (about 1.9 : 1), JPG or PNG. Keep text away from the edges.',
  'rules': '',
};

const _acStepFields = [
  F('title', 'Step title'),
  F('body', 'Step text', 'area'),
  F('image', 'Demo picture for this step (optional)', 'image'),
  F('visible', 'Visible to users', 'bool'),
];
const _acDemoFields = [
  F('url', 'Demo picture (what the banner looks like on Home)', 'image'),
  F('caption', 'Caption under the picture (optional)'),
];

Future<void> _call(String path, Map<String, dynamic> body) async {
  final r = await Api.call(path, body: body);
  if (r == null) throw Exception('The server did not answer. Check that the notifier is running.');
  if (r['ok'] != true) throw Exception(s(r['message']).isEmpty ? 'Not done.' : s(r['message']));
}

Widget _thumb(String url, {double w = 120, double h = 64}) => ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: w,
        height: h,
        child: url.startsWith('http')
            ? Image.network(url, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const ColoredBox(color: Colors.black12, child: Icon(Icons.broken_image_outlined)))
            : const ColoredBox(color: Colors.black12, child: Icon(Icons.image_outlined)),
      ),
    );

/// Live preview inside the "Edit texts" sheet and on the tab: title, intro, and a faux Home banner.
Widget _acPreview(Map<String, dynamic> v) {
  final on = v['enabled'] != false;
  final title = s(v['title']).trim().isEmpty ? s(_acDefaults['title']) : s(v['title']).trim();
  final intro = s(v['intro']).trim();
  const gold = Color(0xFFF5B301);
  return Opacity(
    opacity: on ? 1 : .4,
    child: Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: gold.withOpacity(.5)),
        color: gold.withOpacity(.06),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.campaign_rounded, color: gold),
          const SizedBox(width: 8),
          Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
        ]),
        if (intro.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(intro, style: const TextStyle(fontSize: 12.5, height: 1.4))),
        const SizedBox(height: 10),
        Text('${s(v['minAds'])} ads to unlock  ·  ${s(v['pointsPerAd'])} points per ad  ·  min bid ${s(v['minBid'])}  ·  ${s(v['roundDays'])} day rounds',
            style: const TextStyle(fontSize: 11.5, color: Colors.grey)),
      ]),
    ),
  );
}

Widget _fauxBanner() => AspectRatio(
      aspectRatio: 1.9,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Stack(fit: StackFit.expand, children: [
          const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF1E3A8A), Color(0xFF7C3AED)]))),
          Positioned(
            left: 10,
            top: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)),
              child: const Text('Sponsored', style: TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700)),
            ),
          ),
          const Positioned(
            left: 16,
            bottom: 14,
            right: 16,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('Your app name', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
              Text('The winner\'s picture, headline and button show here', style: TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
          ),
        ]),
      ),
    );

/// "2026-03-05T10:00:00+00:00" or "...Z" or without a zone (the server speaks UTC) -> a UTC DateTime.
DateTime? _utc(String iso) {
  var t = iso.trim();
  if (t.isEmpty) return null;
  if (t.contains('T') && !RegExp(r'(Z|[+-]\d\d(:?\d\d)?)$').hasMatch(t)) t = '${t}Z';
  return DateTime.tryParse(t)?.toUtc();
}

/// "ended", "3d 04h", "5h 20m", "40 min".
String _left(DateTime? end) {
  if (end == null) return '-';
  final d = end.difference(DateTime.now().toUtc());
  if (d.inMinutes <= 0) return 'ended';
  if (d.inHours >= 48) return '${d.inDays}d ${d.inHours % 24}h';
  if (d.inHours >= 1) return '${d.inHours}h ${d.inMinutes % 60}m';
  return '${d.inMinutes} min';
}

/// "5 Mar 10:00 UTC".
String _utcText(DateTime? d) {
  if (d == null) return '-';
  const mon = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.day} ${mon[d.month - 1]} ${two(d.hour)}:${two(d.minute)} UTC';
}

Widget _label(String text, {int? count}) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(count == null ? text : '$text ($count)', style: const TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.bold, letterSpacing: .4)),
    );

Widget _hint(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
      child: Text(text, style: const TextStyle(color: Colors.grey, fontSize: 12, height: 1.4)),
    );

/// One number with a caption: the four boxes at the top of the tab.
Widget _stat(IconData icon, String value, String caption, Color color) => Expanded(
      child: Card(
        margin: const EdgeInsets.symmetric(horizontal: 3),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(height: 4),
            Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            Text(caption, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10.5, color: Colors.grey)),
          ]),
        ),
      ),
    );

/// A folded section: the rarely used editing tools stay out of the way of the daily work.
Widget _fold(BuildContext c, String title, String subtitle, IconData icon, List<Widget> children) => Card(
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: Theme.of(c).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          leading: Icon(icon),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    );

Future<Widget> auctionTab(BuildContext c, VoidCallback rl) async {
  final m = await Db.map('auctionConfig');
  final shown = {..._acDefaults, ...m};
  final over = await Api.call('/admin/auction/overview');
  final enabled = shown['enabled'] != false;

  List<Map<String, dynamic>> listOf(Object? raw) => [
        if (raw is List)
          for (final x in raw)
            if (x is Map) Map<String, dynamic>.from(x),
      ];
  final steps = listOf(m['steps']);
  final demos = listOf(m['demoImages']);
  final rounds = listOf(over?['rounds']);
  final bids = listOf(over?['bids']);
  final banners = listOf(over?['banners']);
  final open = rounds.where((r) => s(r['status']) == 'open').toList();
  final round = open.isEmpty ? null : open.first;
  final ads = over?['ads'] is Map ? Map<String, dynamic>.from(over!['ads'] as Map) : <String, dynamic>{};
  final s2s = ads['requireS2S'] != false;
  final review = banners.where((b) => s(b['status']) == 'pending').toList();
  final others = banners.where((b) => s(b['status']) != 'pending').toList();

  Future<void> saveList(String key, List<Map<String, dynamic>> list, String what) => act(c, () async {
        await Db.upd('auctionConfig', {key: list});
        await Db.audit('AUCTION', 'config', 'auctionConfig', 'Auction $key', what);
      }, rl);

  Future<void> editItem(String key, List<Map<String, dynamic>> list, List<F> fields, int? i, String title, int max) async {
    final x = await editSheet(c, i == null ? 'New $title' : 'Edit $title', fields, i == null ? {'visible': true} : list[i]);
    if (x == null || !c.mounted) return;
    final row = <String, dynamic>{for (final f in fields) f.k: f.t == 'bool' ? x[f.k] != false : s(x[f.k]).trim()};
    if (key == 'demoImages' && s(row['url']).isEmpty) return toast(c, 'Add a picture');
    if (key == 'steps' && s(row['title']).isEmpty && s(row['body']).isEmpty) return toast(c, 'Write a title or a text for the step');
    final next = [...list];
    if (i == null) {
      if (next.length >= max) return toast(c, 'Maximum $max');
      next.add(row);
    } else {
      next[i] = row;
    }
    await saveList(key, next, i == null ? 'added' : 'edited');
  }

  Widget listCard(String key, List<Map<String, dynamic>> list, List<F> fields, String title, int max, {required bool picture}) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text(key == 'steps' ? 'STEPS ON THE PAGE' : 'DEMO PICTURES', style: const TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.bold))),
        TextButton.icon(icon: const Icon(Icons.add), label: Text('Add $title'), onPressed: () => editItem(key, list, fields, null, title, max)),
      ]),
      if (list.isEmpty)
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text(
            key == 'steps'
                ? 'No steps of your own yet, so developers see the built-in four: Watch ads, Place your bid, Highest bid wins, Upload your banner. Add steps (with demo pictures) to replace them.'
                : 'No demo pictures yet. Add screenshots of how the banner looks on Home so developers understand what they are bidding for.',
            style: const TextStyle(color: Colors.grey, fontSize: 12, height: 1.4),
          ),
        ),
      for (var i = 0; i < list.length; i++)
        Card(
          child: ListTile(
            leading: _thumb(s(list[i][picture ? 'url' : 'image']), w: 64, h: 44),
            title: Text(s(list[i][picture ? 'caption' : 'title']).isEmpty ? (picture ? '(no caption)' : '(no title)') : s(list[i][picture ? 'caption' : 'title']), maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: picture ? null : Text(s(list[i]['body']), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
            onTap: () => editItem(key, list, fields, i, title, max),
            trailing: PopupMenuButton<String>(
              onSelected: (v) async {
                final next = [...list];
                if (v == 'up' && i > 0) {
                  final t = next.removeAt(i);
                  next.insert(i - 1, t);
                  await saveList(key, next, 'moved');
                } else if (v == 'down' && i < next.length - 1) {
                  final t = next.removeAt(i);
                  next.insert(i + 1, t);
                  await saveList(key, next, 'moved');
                } else if (v == 'hide') {
                  next[i] = {...next[i], 'visible': next[i]['visible'] == false};
                  await saveList(key, next, 'visibility');
                } else if (v == 'del') {
                  if (!await confirm(c, 'Delete this $title?', '') || !c.mounted) return;
                  next.removeAt(i);
                  await saveList(key, next, 'deleted');
                }
              },
              itemBuilder: (_) => [
                if (i > 0) const PopupMenuItem(value: 'up', child: Text('Move up')),
                if (i < list.length - 1) const PopupMenuItem(value: 'down', child: Text('Move down')),
                if (!picture) PopupMenuItem(value: 'hide', child: Text(list[i]['visible'] == false ? 'Show to users' : 'Hide from users')),
                const PopupMenuItem(value: 'del', child: Text('Delete')),
              ],
            ),
          ),
        ),
    ]);
  }

  Future<void> review_(Map<String, dynamic> b, String action) async {
    var note = '';
    if (action == 'reject') {
      final x = await editSheet(c, 'Why is it rejected?', const [F('note', 'Message to the developer', 'area')], {'note': 'Please upload a clearer picture without too much text.'});
      if (x == null || !c.mounted) return;
      note = s(x['note']);
    } else if (action == 'remove') {
      if (!await confirm(c, 'Take this banner down?', 'It disappears from Home right away.') || !c.mounted) return;
    }
    await act(c, () async {
      await _call('/admin/auction/banner', {'id': b['id'], 'action': action, 'note': note});
      await Db.audit('AUCTION', 'banner', s(b['id']), 'Auction banner $action', s(b['app_name']));
    }, rl, action == 'approve' ? 'Approved: it is live on Home' : 'Done');
  }

  Widget bannerCard(Map<String, dynamic> b) {
    final st = s(b['status']);
    final col = st == 'approved' ? Colors.green : st == 'pending' ? Colors.orange : st == 'rejected' ? Colors.red : Colors.grey;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            tagChip(st.toUpperCase(), col),
            Expanded(child: Text('${s(b['app_name'])}  ·  ${s(b['dev_name'])}  ·  ${s(b['amount'])} pts  ·  round ${s(b['round_id'])}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
          ]),
          if (s(b['image_url']).isNotEmpty) ...[
            const SizedBox(height: 8),
            _thumb(s(b['image_url']), w: double.infinity, h: 140),
            const SizedBox(height: 4),
            Text('${s(b['title'])}${s(b['subtitle']).isEmpty ? '' : '  ·  ${s(b['subtitle'])}'}${s(b['button_text']).isEmpty ? '' : '  [${s(b['button_text'])}]'}', style: const TextStyle(fontSize: 12)),
          ] else if (st == 'awaiting')
            Text('Waiting for the winner\'s picture (deadline ${s(b['submit_by']).split('.').first.replaceAll('T', ' ')})', style: const TextStyle(fontSize: 12, color: Colors.grey)),
          if (s(b['admin_note']).isNotEmpty) Text('Note: ${s(b['admin_note'])}', style: const TextStyle(fontSize: 11.5, color: Colors.grey)),
          Wrap(spacing: 8, children: [
            if (st == 'pending' || st == 'rejected') FilledButton.tonal(onPressed: () => review_(b, 'approve'), child: const Text('Approve')),
            if (st == 'pending') OutlinedButton(onPressed: () => review_(b, 'reject'), child: const Text('Reject')),
            if (st == 'approved') OutlinedButton(onPressed: () => review_(b, 'remove'), child: const Text('Take down')),
          ]),
        ]),
      ),
    );
  }

  final end = _utc(round == null ? '' : s(round['ends_at']));
  final slots = round == null ? 1 : (int.tryParse(s(round['slots'])) ?? 1).clamp(1, 99);
  num top = 0;
  for (final b in bids) {
    final n = num.tryParse(s(b['amount'])) ?? 0;
    if (n > top) top = n;
  }

  Widget roundCard() => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(round == null ? Icons.pause_circle_outline_rounded : Icons.timer_outlined, color: round == null ? Colors.grey : Colors.green),
              const SizedBox(width: 8),
              Expanded(
                child: Text(round == null ? 'No round is running' : 'Round ${s(round['id'])} is running',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              ),
            ]),
            if (round != null) ...[
              const SizedBox(height: 6),
              Text('Ends in ${_left(end)}  ·  ${_utcText(end)}', style: const TextStyle(fontSize: 12.5)),
              Text('${s(round['slots'])} winner(s)  ·  ${s(round['min_ads'])} ads to unlock bidding', style: const TextStyle(fontSize: 12, color: Colors.grey)),
            ] else
              _hint(shown['autoRounds'] != false
                  ? 'The server starts the next round by itself within a minute while the auction is ON.'
                  : 'Automatic rounds are OFF. Start a round yourself.'),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (round == null)
                FilledButton.icon(
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Start a round now'),
                  onPressed: () => act(c, () => _call('/admin/auction/round', {'action': 'start'}), rl, 'Round started'),
                )
              else ...[
                OutlinedButton.icon(
                  icon: const Icon(Icons.flag_rounded),
                  label: const Text('End round now'),
                  onPressed: () async {
                    if (!await confirm(c, 'End this round now?', 'The highest bid wins and pays its points. Others keep their points.') || !c.mounted) return;
                    await act(c, () => _call('/admin/auction/round', {'action': 'close'}), rl, 'Round closed');
                  },
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.cancel_outlined),
                  label: const Text('Cancel round'),
                  onPressed: () async {
                    if (!await confirm(c, 'Cancel this round?', 'Nobody wins and nobody pays. All bids are discarded.') || !c.mounted) return;
                    await act(c, () => _call('/admin/auction/round', {'action': 'cancel'}), rl, 'Round cancelled');
                  },
                ),
              ],
              OutlinedButton.icon(
                icon: const Icon(Icons.stars_rounded),
                label: const Text('Give points'),
                onPressed: () async {
                  final x = await editSheet(c, 'Give or take points', const [F('uid', 'User id (uid)'), F('points', 'Points (negative takes away)', 'num')], {'points': 100});
                  if (x == null || !c.mounted) return;
                  await act(c, () async {
                    await _call('/admin/auction/points', {'uid': s(x['uid']).trim(), 'points': x['points']});
                    await Db.audit('AUCTION', 'points', s(x['uid']), 'Auction points', s(x['points']));
                  }, rl);
                },
              ),
            ]),
          ]),
        ),
      );

  Widget bidRow(int i) {
    final b = bids[i];
    final winning = i < slots;
    return ListTile(
      dense: true,
      tileColor: winning ? const Color(0xFFF5B301).withOpacity(.08) : null,
      leading: CircleAvatar(
        radius: 13,
        backgroundColor: winning ? const Color(0xFFF5B301) : null,
        child: Text('${i + 1}', style: TextStyle(fontSize: 11, color: winning ? Colors.black : null, fontWeight: FontWeight.w700)),
      ),
      title: Text('${s(b['app_name'])}  ·  ${s(b['dev_name'])}', maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(s(b['uid']), style: const TextStyle(fontSize: 10.5)),
      trailing: Text('${s(b['amount'])} pts', style: const TextStyle(fontWeight: FontWeight.w800)),
    );
  }

  return listPage([
    Wrap(runSpacing: 4, children: [
      tagChip(enabled ? 'AUCTION ON' : 'AUCTION OFF', enabled ? Colors.green : Colors.orange),
      tagChip(round == null ? 'NO OPEN ROUND' : 'ROUND ${s(round['id'])} OPEN', round == null ? Colors.grey : Colors.green),
      if (review.isNotEmpty) tagChip('${review.length} TO REVIEW', Colors.orange),
      if (over == null) tagChip('SERVER NOT REACHABLE', Colors.red),
      if (over != null && !s2s) tagChip('ADS NOT SERVER-VERIFIED', Colors.orange),
    ]),
    const SizedBox(height: 8),
    // One tap to close or open the whole auction.
    Card(
      child: SwitchListTile(
        secondary: Icon(enabled ? Icons.gavel_rounded : Icons.block_rounded, color: enabled ? Colors.green : Colors.orange),
        title: Text(enabled ? 'Auction is ON' : 'Auction is OFF', style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(
          enabled
              ? 'Developers can earn points and bid. Switch OFF to close the whole auction at once.'
              : 'Developers see "auction is closed" and the "Promote your app" card is hidden in the app.',
          style: const TextStyle(fontSize: 12),
        ),
        value: enabled,
        onChanged: (v) async {
          if (!v) {
            final ok = await confirm(
                c,
                'Turn the auction OFF?',
                'Earning points and bidding stop at once. A running round is frozen, not cancelled: nothing closes while it is OFF, '
                'and when you turn it ON again an overdue round closes right away with the bids it has. Use "Cancel round" if you want it gone.');
            if (!ok || !c.mounted) return;
          }
          await act(c, () async {
            await Db.upd('auctionConfig', {'enabled': v});
            await Db.audit('AUCTION', 'config', 'auctionConfig', 'Auction switch', v ? 'on' : 'off');
          }, rl, v ? 'Auction is ON' : 'Auction is OFF');
        },
      ),
    ),
    if (over != null && !s2s)
      const Padding(
        padding: EdgeInsets.only(top: 8),
        child: Text(
          'Ads settings > "Require Unity server-to-server verification" is OFF, so points are granted when the app says an ad finished. '
          'That works, but a modified app could fake it (the daily limit per account caps the damage). Turn S2S on once your Unity callback is set up.',
          style: TextStyle(fontSize: 12, color: Colors.orange, height: 1.4),
        ),
      ),
    const SizedBox(height: 10),
    Row(children: [
      _stat(Icons.timer_outlined, round == null ? '-' : _left(end), 'time left', Colors.green),
      _stat(Icons.gavel_rounded, '${bids.length}', 'bids', Colors.blue),
      _stat(Icons.emoji_events_outlined, bids.isEmpty ? '-' : '$top', 'top bid', const Color(0xFFF5B301)),
      _stat(Icons.smart_display_outlined, s(over?['adsToday'] ?? 0), 'ads today', Colors.purple),
    ]),
    const SizedBox(height: 12),
    // 1. What needs a decision today comes first.
    _label('BANNERS TO REVIEW', count: review.length),
    if (review.isEmpty) _hint('Nothing is waiting for approval.'),
    for (final b in review) bannerCard(b),
    const SizedBox(height: 8),
    // 2. The round and its controls, in one place.
    _label('ROUND'),
    roundCard(),
    const SizedBox(height: 12),
    // 3. Who is ahead right now. The gold rows are the ones that would win if the round ended now.
    _label('CURRENT BIDS', count: bids.length),
    if (bids.isEmpty) _hint('No bids in the open round.'),
    if (bids.isNotEmpty)
      Card(
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          for (var i = 0; i < bids.length && i < 20; i++) ...[
            bidRow(i),
            if (i == slots - 1 && bids.length > slots)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                child: Row(children: [
                  const Expanded(child: Divider()),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text('Winning line  ·  top $slots win', style: const TextStyle(fontSize: 10.5, color: Colors.grey, fontWeight: FontWeight.w700)),
                  ),
                  const Expanded(child: Divider()),
                ]),
              ),
          ],
          if (bids.length > 20) _hint('Showing the first 20 of ${bids.length} bids.'),
        ]),
      ),
    const SizedBox(height: 12),
    _label('WINNERS AND BANNERS', count: others.length),
    if (others.isEmpty) _hint('No winners yet.'),
    for (final b in others.take(12)) bannerCard(b),
    const SizedBox(height: 12),
    // 4. Editing tools, folded: texts, demo pictures and steps change rarely.
    _fold(c, 'Page content', 'Texts, rules, demo pictures and steps developers read', Icons.edit_note_rounded, [
      _label('PREVIEW (the top of the page developers see)'),
      _acPreview(shown),
      const SizedBox(height: 10),
      _label('DEMO: how a winning banner looks on Home'),
      _fauxBanner(),
      const SizedBox(height: 10),
      FilledButton.icon(
        icon: const Icon(Icons.edit),
        label: const Text('Edit texts and rules'),
        onPressed: () async {
          final x = await editSheet(c, 'Banner auction', _acFields, shown, preview: _acPreview);
          if (x == null || !c.mounted) return;
          final out = <String, Object?>{for (final f in _acFields) f.k: x[f.k]};
          await act(c, () async {
            await Db.upd('auctionConfig', out);
            await Db.audit('AUCTION', 'config', 'auctionConfig', 'Auction settings', enabled ? 'on' : 'off');
          }, rl);
        },
      ),
      const SizedBox(height: 14),
      listCard('demoImages', demos, _acDemoFields, 'demo picture', 8, picture: true),
      const SizedBox(height: 12),
      listCard('steps', steps, _acStepFields, 'step', 12, picture: false),
    ]),
    const SizedBox(height: 8),
    _fold(c, 'How the auction works', 'A short reminder of the whole flow', Icons.help_outline_rounded, const [
      Text(
        'Developers watch rewarded ads to earn points (every verified ad = points, and it counts toward the "ads to unlock bidding" rule), '
        'then bid for one of their live apps. When the round ends the highest bid(s) win and pay their bid; everyone else keeps their points. '
        'The winner uploads a banner picture; you approve it here and it appears on Home (labelled "Sponsored") for the number of days you set, then disappears by itself. '
        'A winner who does not upload in time forfeits the win and gets the points back. '
        'Everything on the page developers read (texts, steps, demo pictures) is edited in "Page content" and shows at once, no app update needed.',
        style: TextStyle(fontSize: 12, color: Colors.grey, height: 1.4),
      ),
    ]),
  ]);
}
