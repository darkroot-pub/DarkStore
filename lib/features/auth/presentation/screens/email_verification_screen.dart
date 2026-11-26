import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../../../widgets/popup_frame.dart';
import '../../../../theme/palette.dart';

class EmailVerificationScreen extends StatefulWidget {
  const EmailVerificationScreen({super.key});
  @override
  State<EmailVerificationScreen> createState() =>
      _EmailVerificationScreenState();
}

class _EmailVerificationScreenState extends State<EmailVerificationScreen> {
  Timer? _timer;
  bool _sending = false;
  String? _msg;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => _check());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    await user.reload();
    if (FirebaseAuth.instance.currentUser?.emailVerified == true && mounted) {
      Navigator.of(context, rootNavigator: true).pop();
    }
  }

  Future<void> _resend() async {
    setState(() {
      _sending = true;
      _msg = null;
    });
    try {
      await FirebaseAuth.instance.currentUser?.sendEmailVerification();
      if (!mounted) return;
      setState(() => _msg = 'Verification email sent.');
    } catch (e) {
      setState(() => _msg = '$e');
    } finally {
      setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = FirebaseAuth.instance.currentUser?.email ?? '';
    return Scaffold(
      backgroundColor: Pal.bgTop,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 32),
              Icon(Icons.mark_email_unread_outlined,
                  size: 56, color: Pal.accent),
              const SizedBox(height: 16),
              const Text('Verify your email',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text(
                'We sent a link to $email. Open it, then return here.',
                style: TextStyle(color: Pal.sub, height: 1.4),
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _sending ? null : _resend,
                style: FilledButton.styleFrom(
                    backgroundColor: Pal.accentFill),
                child: Text(_sending ? 'Sending…' : 'Resend email'),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => Navigator.of(context, rootNavigator: true).pop(),
                child: const Text('Skip for now'),
              ),
              if (_msg != null) ...[
                const SizedBox(height: 12),
                Text(_msg!, style: TextStyle(color: Pal.sub)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens the e-mail verification as a popup.
Future<void> showEmailVerificationPopup(BuildContext context) =>
    showPopupPage<void>(context, const EmailVerificationScreen(), dismissible: true);
