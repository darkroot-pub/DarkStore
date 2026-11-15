import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/services/auth_service.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/services/device_guard_service.dart';
import '../../../../core/state/announce_provider.dart';
import '../../../../data/models/support_config.dart';
import '../../../../widgets/support_buttons.dart';

/// The one place a suspended person sees what happened: why, which account is suspended and,
/// when the phone has another (first) account, which one they can keep using.
class SuspensionScreen extends ConsumerStatefulWidget {
  const SuspensionScreen({super.key});
  @override
  ConsumerState<SuspensionScreen> createState() => _SuspensionScreenState();
}

class _SuspensionScreenState extends ConsumerState<SuspensionScreen> {
  Map<String, dynamic>? _info;
  String _savedReason = '';
  bool _loading = true, _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final p = await SharedPreferences.getInstance();
      _savedReason = p.getString('suspension_reason') ?? '';
      final res = await DeviceGuardService.instance.suspensionInfo();
      _info = res['ok'] == true ? res : null;
      _failed = _info == null;
    } catch (_) {
      _failed = true;
    }
    if (mounted) setState(() => _loading = false);
  }

  /// Puts the account and the reason on the clipboard so the person can paste them to support.
  Future<void> _copyDetails(String account, String reason) async {
    try {
      await Clipboard.setData(ClipboardData(text: 'DarkStore account: $account\nStatus: suspended\nReason: $reason'));
    } catch (_) {}
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ref.tr('help_copy_done'))));
  }

  Future<void> _signOut() async {
    await AuthService().signOut();
    if (mounted) context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    final reason = (_info?['reason'] ?? '').toString().trim().isNotEmpty
        ? _info!['reason'].toString()
        : (_savedReason.isNotEmpty ? _savedReason : 'Your account was suspended. Please contact the DarkStore admin.');
    final mine = (_info?['yourMasked'] ?? FirebaseAuth.instance.currentUser?.email ?? '').toString();
    final first = (_info?['primaryMasked'] ?? '').toString();
    final canContinue = _info?['canContinue'] == true && first.isNotEmpty;
    // support block: the admin's settings (Support tab), with a working default link
    final support = ref.watch(supportProvider).valueOrNull ?? const SupportConfig();
    final title = support.suspendTitle.isNotEmpty ? support.suspendTitle : ref.tr('susp_title');
    final helpText = support.suspendHelp.isNotEmpty ? support.suspendHelp : ref.tr('susp_help');

    Widget account(String label, String who, String tag, Color c, IconData icon) => Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: c.withOpacity(.12), borderRadius: BorderRadius.circular(16), border: Border.all(color: c.withOpacity(.45))),
          child: Row(children: [
            Icon(icon, color: c),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: const TextStyle(color: Colors.white60, fontSize: 12)),
                Text(who, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
              ]),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(99)),
              child: Text(tag, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
            ),
          ]),
        );

    return PopScope(
      canPop: false, // no way back into the app
      child: Scaffold(
        backgroundColor: const Color(0xFF0B1020),
        body: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(padding: const EdgeInsets.all(24), children: [
                  const SizedBox(height: 16),
                  const Icon(Icons.gpp_bad_rounded, color: Colors.redAccent, size: 60),
                  const SizedBox(height: 14),
                  Text(title, style: const TextStyle(color: Colors.white, fontSize: 27, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  Text(reason, style: TextStyle(color: Colors.white.withOpacity(.78), height: 1.45, fontSize: 15)),
                  if (mine.isNotEmpty) account('This account', mine, 'SUSPENDED', Colors.redAccent, Icons.person_off_rounded),
                  if (canContinue) ...[
                    account('First account on this phone', first, 'ACTIVE', const Color(0xFF2EC4B6), Icons.verified_user_rounded),
                    const SizedBox(height: 14),
                    Text(
                      'For security, only one account can be used on each phone. You can still keep using your first account ($first). Sign out here and sign in with it.',
                      style: const TextStyle(color: Color(0xFF7FE3D8), height: 1.45, fontSize: 14),
                    ),
                  ],
                  if (_failed)
                    Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: Row(children: [
                        const Expanded(child: Text("Couldn't load more details.", style: TextStyle(color: Colors.white54, fontSize: 13))),
                        TextButton(onPressed: _load, child: const Text('Retry')),
                      ]),
                    ),
                  const SizedBox(height: 26),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _signOut,
                      icon: const Icon(Icons.logout_rounded),
                      label: Text(canContinue ? 'Sign out and use my first account' : 'Sign out'),
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                    ),
                  ),
                  if (support.showOnSuspend) ...[
                    const SizedBox(height: 22),
                    Text(helpText, style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.4)),
                    if (support.responseNote.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(support.responseNote, style: const TextStyle(color: Colors.white54, fontSize: 12.5)),
                      ),
                    SupportButtons(
                      cfg: support,
                      dark: true,
                      telegramText: ref.tr('help_tg'),
                      emailText: ref.tr('help_email'),
                      websiteText: ref.tr('help_web'),
                      copiedText: ref.tr('help_copied'),
                    ),
                    TextButton.icon(
                      onPressed: () => _copyDetails(mine, reason),
                      icon: const Icon(Icons.copy_rounded, size: 16, color: Colors.white60),
                      label: Text(ref.tr('help_copy'), style: const TextStyle(color: Colors.white60, fontSize: 13)),
                    ),
                  ] else ...[
                    const SizedBox(height: 14),
                    Text(helpText, style: const TextStyle(color: Colors.white54, fontSize: 13)),
                  ],
                ]),
        ),
      ),
    );
  }
}
