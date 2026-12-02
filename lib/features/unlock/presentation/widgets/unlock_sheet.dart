import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/services/ads_service.dart';
import '../../../../core/services/notifier_api.dart';
import '../../../../core/services/unlock_service.dart';
import '../../../../data/models/app_ads_config.dart';
import '../../../../core/utils/providers.dart';
import '../../../../data/models/app_model.dart';
import '../../../../widgets/app_dialog.dart';
import '../../../../widgets/app_icon.dart';

const _kPendingTx = 'pending_reward_tx';

/// Call before a download/install. Returns true when the app may be installed now.
Future<bool> ensureUnlocked(BuildContext context, WidgetRef ref, AppModel app) async {
  try {
    final cfg = await ref.read(appAdsProvider.future).timeout(const Duration(seconds: 6));
    // The unlock counts only while it is still valid for the version we are about to install (reset / new version).
    final rows = isRealUser ? await ref.read(userUnlockRowsProvider.future).timeout(const Duration(seconds: 6)) : const <String, UnlockRow>{};
    // Orion / F-Droid apps follow the admin's per-source switch (read only for those apps).
    final glob = sourceOfId(app.id).isEmpty
        ? const AdsGlobalConfig()
        : await ref.read(adsGlobalProvider.future).timeout(const Duration(seconds: 6));
    final acfg = effectiveAdsConfig(app.id, cfg, glob);
    final unlocked = <String>{if (unlockStillValid(rows[app.id], acfg, app.versionCode)) app.id};
    final g = gateForConfig(app.id, acfg, unlocked);
    if (g == Gate.open) return true;
    if (!context.mounted) return false;
    if (g == Gate.blocked) {
      await showInfoDialog(context,
          icon: Icons.block_rounded, iconColor: Colors.red, title: 'Not available', message: 'This app is not available for installation right now.');
      return false;
    }
  } catch (_) {
    // Settings could not be loaded: do NOT guess. Ask the user to retry.
    if (context.mounted) {
      await showInfoDialog(context,
          icon: Icons.wifi_off_rounded, iconColor: Colors.orange, title: 'Connection problem', message: 'Could not check this app. Please check your internet and try again.');
    }
    return false;
  }
  if (!context.mounted) return false;
  if (!isRealUser) {
    await showInfoDialog(context,
        icon: Icons.login_rounded, iconColor: Colors.blue, title: 'Sign in to unlock', message: 'Unlocked apps are saved to your account. Please sign in first.');
    if (context.mounted) context.push('/login');
    return false;
  }
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => UnlockSheet(app: app),
  );
  return ok == true;
}

enum _P { intro, starting, loadingAd, showing, verifying, pending, success, error }

class UnlockSheet extends ConsumerStatefulWidget {
  final AppModel app;
  const UnlockSheet({super.key, required this.app});
  @override
  ConsumerState<UnlockSheet> createState() => _UnlockSheetState();
}

class _UnlockSheetState extends ConsumerState<UnlockSheet> {
  _P p = _P.intro;
  String err = '';
  String? tx;
  late final String uid = FirebaseAuth.instance.currentUser?.uid ?? '';
  List<Map<String, dynamic>> unlocked = [];
  bool intendedUnlocked = false;
  int _per = 1; // apps one ad unlocks for this app; set in build(), read by _label()

  @override
  void initState() {
    super.initState();
    _resumePending();
  }

  Future<void> _savePending(String? t) async {
    final sp = await SharedPreferences.getInstance();
    if (t == null) {
      await sp.remove(_kPendingTx);
    } else {
      await sp.setString(_kPendingTx, '$uid|$t');
    }
  }

  /// An ad may already have been earned (app closed, offline…): check it, never ask for a new ad first.
  Future<void> _resumePending() async {
    final v = (await SharedPreferences.getInstance()).getString(_kPendingTx) ?? '';
    if (!v.startsWith('$uid|')) return;
    tx = v.substring(uid.length + 1);
    if (mounted) setState(() => p = _P.verifying);
    await _poll(quick: true);
  }

  bool get _sameUser => FirebaseAuth.instance.currentUser?.uid == uid && uid.isNotEmpty;

  Future<void> _watch() async {
    if (!_sameUser) return _fail('You were signed out. Please sign in again.');
    try {
      if (tx == null) {
        setState(() => p = _P.starting);
        final r = await NotifierApi.instance.post('/ads/reward/start', {'appId': widget.app.id});
        if (!mounted) return;
        if (r['alreadyUnlocked'] == true || r['notRequired'] == true) {
          Navigator.pop(context, true);
          return;
        }
        if (r['ok'] != true) return _fail(_friendly(r));
        tx = '${r['txId']}';
        final ok = await AdsService.instance.ensureInit(
          gameId: '${r['gameId']}',
          placementId: '${r['placementId']}',
          testMode: r['testMode'] == true,
        );
        if (!ok) return _fail('Ads could not start. ${AdsService.instance.lastError}');
      }
      setState(() => p = _P.loadingAd);
      if (!await AdsService.instance.waitReady()) {
        final why = AdsService.instance.lastError;
        return _fail('No ad could be loaded right now.${why.isEmpty ? '' : '\n$why'}');
      }
      if (!mounted) return;
      setState(() => p = _P.showing);
      final t = tx!;
      final out = await AdsService.instance.show(
        serverId: t,
        onShown: () => NotifierApi.instance.post('/ads/reward/event', {'txId': t, 'event': 'shown'}),
      );
      if (!mounted) return;
      if (out == AdOutcome.completed) {
        await _savePending(t);
        await NotifierApi.instance.post('/ads/reward/event', {'txId': t, 'event': 'completed'});
        if (!mounted) return;
        setState(() => p = _P.verifying);
        await _poll();
      } else {
        NotifierApi.instance.post('/ads/reward/event', {'txId': t, 'event': out == AdOutcome.skipped ? 'skipped' : 'failed'});
        tx = null; // nothing was earned: a new attempt starts fresh
        _fail(out == AdOutcome.skipped
            ? 'The ad was closed before it finished, so no apps were unlocked. Watch the full ad to unlock.'
            : 'The ad could not be shown. No reward was given. Please retry.');
      }
    } catch (e) {
      _fail('Something went wrong. Please retry.');
    }
  }

  /// Ask the server what happened. Backoff; pending is kept (and re-checkable) instead of asking for another ad.
  Future<void> _poll({bool quick = false}) async {
    final t = tx;
    if (t == null) return;
    final tries = quick ? 3 : 10;
    for (var i = 0; i < tries; i++) {
      if (!mounted) return;
      if (!_sameUser) return _fail('You were signed out. Please sign in again.');
      final r = await NotifierApi.instance.post('/ads/reward/claim', {'txId': t});
      if (!mounted) return;
      final st = '${r['status'] ?? ''}';
      if (r['ok'] == true && st == 'granted') {
        await _savePending(null);
        unlocked = ((r['unlocked'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        intendedUnlocked = r['intendedUnlocked'] == true;
        setState(() => p = _P.success);
        return;
      }
      if (st == 'expired' || st == 'rejected' || r['code'] == 'not_found') {
        await _savePending(null);
        tx = null;
        return setState(() { p = _P.intro; });
      }
      await Future.delayed(Duration(milliseconds: 1200 + i * 600));
    }
    if (mounted) setState(() => p = _P.pending); // reward may be earned; can be checked again
  }

  String _friendly(Map r) {
    switch ('${r['code']}') {
      case 'nothing_to_unlock': return 'Everything is already unlocked.';
      case 'login_required': return 'Please sign in to unlock apps.';
      case 'rate_limited': return 'Too many attempts. Try again later.';
      case 'disabled': return 'Unlocking is switched off right now.';
      default: return '${r['message'] ?? 'Could not start. Please retry.'}';
    }
  }

  void _fail(String m) {
    if (!mounted) return;
    setState(() { p = _P.error; err = m; });
  }

  @override
  Widget build(BuildContext context) {
    // Live: if the admin turned ads off / the app got unlocked while open, close and continue.
    final cfg = ref.watch(appAdsProvider).valueOrNull ?? const {};
    final un = ref.watch(userUnlocksProvider).valueOrNull ?? const <String>{};
    final external = sourceOfId(widget.app.id).isNotEmpty;
    final acfg = effectiveAdsConfig(widget.app.id, cfg, ref.watch(adsGlobalProvider).valueOrNull ?? const AdsGlobalConfig());
    final g = gateForConfig(widget.app.id, acfg, un);
    if (g == Gate.open && (p == _P.intro || p == _P.error)) {
      WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) Navigator.pop(context, true); });
    }
    final left = external ? 0 : lockedEligible(ref.watch(appsProvider).valueOrNull ?? const [], cfg, un).length;
    final per = external ? 1 : (cfg[widget.app.id]?.appsPerReward ?? 3);
    _per = per;
    final rows = ref.watch(userUnlockRowsProvider).valueOrNull ?? const <String, UnlockRow>{};
    final why = unlockWhy(rows[widget.app.id], acfg, widget.app.versionCode);
    final relock = acfg?.relockOnUpdate ?? false;
    final busy = p == _P.starting || p == _P.loadingAd || p == _P.showing || p == _P.verifying;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            AppIcon(url: widget.app.logo, size: 56, radius: 14),
            const SizedBox(width: 12),
            Expanded(child: Text(widget.app.name, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800))),
            IconButton(tooltip: 'Close', onPressed: busy ? null : () => Navigator.pop(context, false), icon: const Icon(Icons.close)),
          ]),
          const SizedBox(height: 14),
          if (p == _P.success) ..._success() else ...[
            Row(children: [
              const Icon(Icons.lock_rounded, color: Color(0xFFF59E0B)),
              const SizedBox(width: 8),
              Text(why == UnlockWhy.none ? 'This app is locked' : 'Unlock again', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ]),
            const SizedBox(height: 8),
            if (why != UnlockWhy.none) ...[
              Text(why == UnlockWhy.newVersion
                  ? 'A new version of ${widget.app.name} is out. Watch one ad to unlock it again.'
                  : 'Please watch one ad again to unlock ${widget.app.name}.'),
              const SizedBox(height: 6),
            ],
            Text(per > 1
                ? 'Watch one rewarded ad to unlock up to $per apps.${relock ? ' Each one stays unlocked until it gets a new version.' : ' They stay unlocked on your account.'}'
                : 'Watch one rewarded ad to unlock this app.${relock ? ' It stays unlocked until its next new version.' : ' It stays unlocked on your account.'}'),
            const SizedBox(height: 6),
            if (!external) Text('$left locked app${left == 1 ? '' : 's'} can still be unlocked.', style: const TextStyle(color: Colors.grey)),
            const SizedBox(height: 16),
            if (p == _P.pending) ...[
              const Text('Your reward is still being confirmed by the ad network. You do not need to watch another ad.'),
              const SizedBox(height: 10),
              FilledButton(onPressed: () { setState(() => p = _P.verifying); _poll(); }, child: const Text('Check again')),
            ] else ...[
              if (p == _P.error) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(err, style: const TextStyle(color: Colors.red))),
              FilledButton.icon(
                onPressed: busy ? null : _watch,
                icon: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.play_circle_fill_rounded),
                label: Text(_label(), style: const TextStyle(fontWeight: FontWeight.w800)),
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
              ),
            ],
          ],
        ]),
      ),
    );
  }

  String _label() => switch (p) {
        _P.starting => 'Preparing…',
        _P.loadingAd => 'Loading ad…',
        _P.showing => 'Playing ad…',
        _P.verifying => 'Confirming reward…',
        _P.error => 'Retry',
        _ => _per > 1 ? 'Watch Ad & Unlock $_per Apps' : 'Watch Ad & Unlock',
      };

  List<Widget> _success() => [
        Row(children: const [Icon(Icons.check_circle_rounded, color: Color(0xFF16A34A)), SizedBox(width: 8), Text('Unlocked!', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18))]),
        const SizedBox(height: 10),
        for (final a in unlocked)
          ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: AppIcon(url: '${a['logo'] ?? ''}', size: 36, radius: 8), title: Text('${a['name']}'), trailing: const Icon(Icons.lock_open_rounded, color: Color(0xFF16A34A))),
        const SizedBox(height: 10),
        FilledButton(
          onPressed: () => Navigator.pop(context, intendedUnlocked || unlocked.any((a) => a['id'] == widget.app.id)),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          child: Text(intendedUnlocked ? 'Install ${widget.app.name}' : 'Done'),
        ),
      ];
}
