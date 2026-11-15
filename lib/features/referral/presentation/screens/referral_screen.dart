import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import '../../../../core/services/device_guard_service.dart';
import '../../../../core/services/notifier_api.dart';
import '../../../../core/state/announce_provider.dart';
import '../../../../data/models/share_config.dart';
import '../../../../widgets/store_scaffold.dart';
import '../../../../theme/palette.dart';
import '../../../premium/presentation/widgets/premium_card.dart';

class ReferralScreen extends ConsumerStatefulWidget {
  const ReferralScreen({super.key});
  @override
  ConsumerState<ReferralScreen> createState() => _ReferralScreenState();
}

class _ReferralScreenState extends ConsumerState<ReferralScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  final _codeCtrl = TextEditingController();
  String? _msg;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _msg = null;
    });
    final h = await DeviceGuardService.instance.deviceHash();
    final res = await NotifierApi.instance.referralMe(h);
    if (!mounted) return;
    setState(() {
      _data = res;
      _loading = false;
    });
  }

  Future<void> _redeem() async {
    final code = _codeCtrl.text.trim().toUpperCase();
    if (code.length != 8) {
      setState(() => _msg = 'Enter the 8-character code.');
      return;
    }
    final h = await DeviceGuardService.instance.deviceHash();
    final res = await NotifierApi.instance.referralRedeem(code, h);
    if (!mounted) return;
    setState(() => _msg = res['message']?.toString() ?? '$res');
    if (res['ok'] == true) await _load();
  }

  Future<void> _claim() async {
    final h = await DeviceGuardService.instance.deviceHash();
    final res = await NotifierApi.instance.referralClaim(h);
    if (!mounted) return;
    setState(() => _msg = res['message']?.toString() ?? '$res');
    if (res['ok'] == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final d = _data ?? {};
    final enabled = d['enabled'] == true;
    final code = '${d['code'] ?? ''}';
    final count = d['count'] ?? 0;
    final required = d['required'] ?? 3;
    final claimed = d['claimed'] ?? 0;
    final blocked = d['blocked'] == true;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: StoreBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 12, 8),
                child: Row(
                  children: [
                    IconButton(tooltip: 'Back', 
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.arrow_back_ios_new, size: 20),
                    ),
                    const Text(
                      'Invite friends',
                      style: TextStyle(
                          fontSize: 20, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                        children: [
                          const PremiumCard(showInviteButton: false),
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.all(18),
                            decoration: BoxDecoration(
                              color: Pal.surface,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Earn Premium',
                                  style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  enabled
                                      ? 'Invite $required friends with your code. Premium is granted by the server after checks — never free on the client.'
                                      : 'Referrals are switched off by the admin right now.',
                                  style: TextStyle(
                                      color: Pal.sub, height: 1.4),
                                ),
                                if (blocked) ...[
                                  const SizedBox(height: 10),
                                  Text(
                                    '${d['message'] ?? 'Referrals blocked on this device.'}',
                                    style: const TextStyle(
                                        color: Colors.redAccent),
                                  ),
                                ],
                                if (enabled && code.isNotEmpty) ...[
                                  const SizedBox(height: 16),
                                  const Text('Your code',
                                      style: TextStyle(
                                          fontWeight: FontWeight.w600)),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 14, vertical: 12),
                                          decoration: BoxDecoration(
                                            color: Pal.field,
                                            borderRadius:
                                                BorderRadius.circular(12),
                                          ),
                                          child: Text(
                                            code,
                                            style: TextStyle(
                                              fontSize: 22,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 2,
                                              color: Pal.accent,
                                            ),
                                          ),
                                        ),
                                      ),
                                      IconButton(tooltip: 'Copy', 
                                        onPressed: () {
                                          Clipboard.setData(
                                              ClipboardData(text: code));
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(const SnackBar(
                                                  content: Text('Copied')));
                                        },
                                        icon: const Icon(Icons.copy),
                                      ),
                                      IconButton(tooltip: 'Share', 
                                        onPressed: () {
                                          Share.share(
                                            (ref.read(shareConfigProvider).valueOrNull ?? const ShareConfig()).inviteText(code),
                                          );
                                        },
                                        icon: const Icon(Icons.share),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 14),
                                  Text('Progress: $count / $required  ·  Rewards claimed: $claimed',
                                      style: TextStyle(
                                          color: Pal.sub)),
                                  const SizedBox(height: 12),
                                  FilledButton(
                                    onPressed: _claim,
                                    style: FilledButton.styleFrom(
                                      backgroundColor:
                                          Pal.accent,
                                    ),
                                    child: const Text('Claim Premium reward'),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.all(18),
                            decoration: BoxDecoration(
                              color: Pal.surface,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Have a code?',
                                  style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 10),
                                TextField(
                                  controller: _codeCtrl,
                                  textCapitalization:
                                      TextCapitalization.characters,
                                  maxLength: 8,
                                  decoration: InputDecoration(
                                    hintText: 'ABCDEFGH',
                                    filled: true,
                                    fillColor: Pal.field,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide.none,
                                    ),
                                  ),
                                ),
                                FilledButton(
                                  onPressed: _redeem,
                                  style: FilledButton.styleFrom(
                                    backgroundColor:
                                        Pal.ink,
                                  ),
                                  child: const Text('Apply code'),
                                ),
                              ],
                            ),
                          ),
                          if (_msg != null) ...[
                            const SizedBox(height: 16),
                            Text(_msg!,
                                style: TextStyle(
                                    color: Pal.sub)),
                          ],
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
