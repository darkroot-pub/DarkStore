import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../boot/boot_gate.dart';
import '../../core/session/session_store.dart';

const Color kSplashColor = Color(0xFF070B18);

/// What the user sees while the app starts: the DarkStore logo on the same deep blue
/// as the Android launch screen. Deliberately STATIC: no painter, no blur, no running
/// animation, so the UI thread is free for the real start-up work. It is on screen only
/// as long as start-up really takes (there is no fixed minimum time).
class BootSplash extends StatelessWidget {
  const BootSplash({super.key});

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: kSplashColor,
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 104,
              height: 104,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(28),
              ),
              child: Image.asset('assets/branding/logo.png', fit: BoxFit.contain),
            ),
            const SizedBox(height: 22),
            const Text.rich(
              TextSpan(children: [
                TextSpan(text: 'Dark', style: TextStyle(color: Colors.white)),
                TextSpan(text: 'Store', style: TextStyle(color: Color(0xFF6CB6FF))),
              ]),
              style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: 1),
            ),
            const SizedBox(height: 28),
            SizedBox(
              width: 120,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: const LinearProgressIndicator(
                  minHeight: 3,
                  backgroundColor: Color(0x33FFFFFF),
                  valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF6CB6FF)),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// The router's '/splash'. After [BootGate] already showed the splash it only hands over
/// at once (same colour, so nothing flashes). Reached any other way, it shows the splash
/// until the saved login is known.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  bool _went = false;

  @override
  void initState() {
    super.initState();
    if (BootGate.introPlayed) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _go());
    } else {
      _afterSession();
    }
  }

  Future<void> _afterSession() async {
    if (SessionStore.snapshot == null) {
      await SessionStore.ready
          .timeout(const Duration(milliseconds: 2500), onTimeout: () {});
    }
    _go();
  }

  void _go() {
    if (!mounted || _went) return;
    _went = true;
    context.go(SessionStore.isLoggedIn ? '/apps' : '/login');
  }

  @override
  Widget build(BuildContext context) => BootGate.introPlayed
      ? const ColoredBox(color: kSplashColor, child: SizedBox.expand())
      : const BootSplash();
}
