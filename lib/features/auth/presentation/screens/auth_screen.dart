import 'dart:async';
import '../../../../core/services/suspension_gate.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'email_verification_screen.dart';
import '../../../../navigation/app_router.dart' show rootNavigatorKey;
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/services/auth_service.dart';
import '../../../../core/services/device_guard_service.dart';
import '../../../../core/session/session_store.dart';
import '../../../../core/services/push_service.dart';
import '../../../../core/services/terms_service.dart';
import '../../../../widgets/agreement_screen.dart';
import '../../../../widgets/app_dialog.dart';

enum _Mode { login, signup, forgot }

/// First screen for anyone who is not signed in. Same layout, colours and
/// wording as the old Kotlin `AuthScreen`: illustration, "Login / Register",
/// e-mail + password, "Forgot Password?", "Continue with Google".
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  static const _ink = Color(0xFF1E293B);
  static const _border = Color(0xFFE2E8F0);
  static const _fill = Color(0xFFF8FAFC);

  final _auth = AuthService();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _pass = TextEditingController();
  _Mode _mode = _Mode.login;
  bool _showPass = false;
  bool _busy = false;
  late final bool _welcomeBack;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _explainSignOut());
    final pending = SessionStore.lostEmail ?? AuthService.recoveredEmail;
    _welcomeBack = pending != null;
    if (pending != null) _email.text = pending;
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _pass.dispose();
    super.dispose();
  }

  void _toast(String m, {int seconds = 3}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
          SnackBar(content: Text(m), duration: Duration(seconds: seconds)));
  }

  String _msg(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-email':
        return 'Please enter a valid email address.';
      case 'weak-password':
        return 'Password must be at least 6 characters.';
      case 'email-already-in-use':
        return 'This email already has an account. Try signing in.';
      case 'wrong-password':
      case 'invalid-credential':
      case 'user-not-found':
        return 'Wrong email or password.';
      case 'user-disabled':
        return 'This account has been disabled. Please contact support.';
      case 'too-many-requests':
        return 'Too many attempts. Try again later.';
      case 'network-request-failed':
        return 'Network error. Check your connection.';
      default:
        return e.message ?? e.code;
    }
  }

  /// Terms & Community Agreement before the first sign-in / sign-up.
  Future<bool> _agreed() async {
    final terms = TermsService();
    // Already accepted this exact text on this phone: no waiting for the network, refresh quietly.
    final cached = await terms.cachedPolicy();
    if (cached != null && !await terms.needsAcceptance(cached)) {
      unawaited(terms.fetchPolicy());
      return true;
    }
    final policy = await terms.fetchPolicy();
    if (!await terms.needsAcceptance(policy)) return true;
    if (!mounted) return false;
    final ok = await showAgreement(context, policy: policy, required: true);
    if (ok) await terms.accept(policy);
    return ok;
  }

  Future<void> _run(Future<void> Function() fn) async {
    setState(() => _busy = true);
    final sw = Stopwatch()..start();
    try {
      await fn();
      debugPrint('LOGIN_MS ${sw.elapsedMilliseconds}');
    } on FirebaseAuthException catch (e) {
      _toast(_msg(e));
    } catch (e) {
      _toast('$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// After a successful sign-in: register the device and refuse suspended
  /// accounts. The router moves away from this page the moment sign-in
  /// succeeds, so the "suspended" popup is shown by whichever login page is
  /// on screen after the sign-out (see [_showSuspendedIfAny]).
  Future<void> _explainSignOut() async {
    // Only when this phone really had a signed-in user whose login is gone.
    // (The old "login expired or was revoked" flag is retired: it also fired
    // after a normal update and told people something that was not true.)
    if (!SessionStore.lostNoticePending) return;
    SessionStore.lostNoticePending = false;
    _toast('Please sign in again to continue.', seconds: 4);
  }

  Future<void> _afterSignIn() async {
    SessionStore.lostEmail = null;
    SessionStore.lostNoticePending = false;
    AuthService.recoveredEmail = null;
    AuthService.afterSignIn();
  }

  Future<void> _submit() async {
    final email = _email.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      _toast('Please enter a valid email address.');
      return;
    }
    if (_mode == _Mode.forgot) {
      await _run(() async {
        await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
        if (!mounted) return;
        await _resetSentDialog(email);
        if (!mounted) return;
        setState(() => _mode = _Mode.login);
      });
      return;
    }
    if (_pass.text.length < 6) {
      _toast('Password must be at least 6 characters.');
      return;
    }
    if (_mode == _Mode.signup && _name.text.trim().isEmpty) {
      _toast('Please enter a display name.');
      return;
    }
    if (!await _agreed()) return;
    final router = GoRouter.of(context);

    await _run(() async {
      if (_mode == _Mode.login) {
        await _auth.signInWithEmail(email, _pass.text);
        await _afterSignIn();
      } else {
        final cred = await _auth.registerWithEmail(email, _pass.text,
            name: _name.text.trim());
        unawaited(Future(() async {
          try {
            await cred.user?.sendEmailVerification(); // e-mail goes out in the background
          } catch (_) {}
        }));
        SessionStore.lostEmail = null;
        await _afterSignIn();
        _toast('Account created. Check your inbox to verify your email.');
        // Router moves to Home; offer the verify page like the Kotlin app.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final c = rootNavigatorKey.currentContext;
          if (c != null) showEmailVerificationPopup(c);
        });
      }
    });
  }

  Future<void> _google() async {
    if (!await _agreed()) return;
    await _run(() async {
      try {
        final cred = await _auth.signInWithGoogle();
        if (cred == null) return; // cancelled
        await _afterSignIn();
      } on FirebaseAuthException {
        rethrow;
      } catch (e) {
        final m = '$e';
        if (m.contains('ApiException: 10')) {
          _toast('Developer Error: SHA-1 fingerprint mismatch or wrong Client ID.',
              seconds: 6);
        } else if (m.contains('ApiException: 12500')) {
          _toast('Sign-in failed. Please try again.');
        } else if (m.toLowerCase().contains('network')) {
          _toast('Network error. Check your connection.');
        } else {
          _toast('Google sign-in failed. $m');
        }
      }
    });
  }

  Future<void> _resetSentDialog(String email) {
    return showInfoDialog(
      context,
      icon: Icons.mark_email_read_rounded,
      iconColor: const Color(0xFF0284C7),
      title: 'Check Your Email',
      message:
          "We've sent a password reset link to $email. Open the email and tap the link to set a new password.",
      content: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: const Color(0xFFFEF3C7),
            borderRadius: BorderRadius.circular(14)),
        child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.info_rounded, color: Color(0xFFB45309), size: 18),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              "Don't see it? Check your Spam or Junk folder — reset emails sometimes land there.",
              style:
                  TextStyle(fontSize: 12, color: Color(0xFF92400E), height: 1.35),
            ),
          ),
        ]),
      ),
    );
  }

  InputDecoration _dec(String label, IconData icon, {Widget? suffix}) {
    OutlineInputBorder b(Color c) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c));
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: Colors.grey),
      floatingLabelStyle: const TextStyle(color: _ink),
      prefixIcon: Icon(icon, color: Colors.grey),
      suffixIcon: suffix,
      filled: true,
      fillColor: _fill,
      enabledBorder: b(_border),
      focusedBorder: b(_ink),
      border: b(_border),
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = switch (_mode) {
      _Mode.login => 'Login',
      _Mode.signup => 'Register',
      _Mode.forgot => 'Reset Password',
    };
    final sub = switch (_mode) {
      _Mode.login => _welcomeBack
          ? 'Welcome back! Please sign in once to continue.'
          : 'Please Sign in to continue.',
      _Mode.signup => 'Please register to login.',
      _Mode.forgot => 'Enter your email to reset.',
    };
    return Theme(
      data: ThemeData(
        brightness: Brightness.light,
        colorScheme: ColorScheme.fromSeed(seedColor: _ink),
        textSelectionTheme: const TextSelectionThemeData(cursorColor: _ink),
      ),
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: SingleChildScrollView(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
                child: Image.asset('assets/branding/auth_illustration.jpg',
                    height: 280, width: double.infinity, fit: BoxFit.contain),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title,
                      style: const TextStyle(
                          fontSize: 32, fontWeight: FontWeight.bold, color: _ink)),
                  const SizedBox(height: 8),
                  Text(sub,
                      style: const TextStyle(fontSize: 14, color: Colors.grey)),
                  const SizedBox(height: 32),
                  if (_mode == _Mode.signup) ...[
                    TextField(
                      controller: _name,
                      style: const TextStyle(color: _ink),
                      textCapitalization: TextCapitalization.words,
                      decoration: _dec('Display Name', Icons.person),
                    ),
                    const SizedBox(height: 16),
                  ],
                  TextField(
                    controller: _email,
                    style: const TextStyle(color: _ink),
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    decoration: _dec('Email Address', Icons.email),
                  ),
                  const SizedBox(height: 16),
                  if (_mode != _Mode.forgot) ...[
                    TextField(
                      controller: _pass,
                      style: const TextStyle(color: _ink),
                      obscureText: !_showPass,
                      autofillHints: const [AutofillHints.password],
                      onSubmitted: (_) => _busy ? null : _submit(),
                      decoration: _dec(
                        'Password',
                        Icons.lock,
                        suffix: IconButton(
                          icon: Icon(
                              _showPass ? Icons.lock_open : Icons.lock,
                              color: _showPass ? _ink : Colors.grey),
                          tooltip: _showPass ? 'Hide password' : 'Show password',
                          onPressed: () => setState(() => _showPass = !_showPass),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (_mode == _Mode.login)
                    Align(
                      alignment: Alignment.centerRight,
                      child: InkWell(
                        onTap: () => setState(() => _mode = _Mode.forgot),
                        child: const Padding(
                          padding: EdgeInsets.only(bottom: 8),
                          child: Text('Forgot Password?',
                              style: TextStyle(
                                  color: _ink,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  if (_busy)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 16),
                      child: Center(
                          child: CircularProgressIndicator(color: _ink)),
                    ),
                  SizedBox(
                    height: 52,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                          backgroundColor: _ink,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24))),
                      onPressed: _busy ? null : _submit,
                      child: Text(
                        switch (_mode) {
                          _Mode.login => 'Sign In',
                          _Mode.signup => 'Sign Up',
                          _Mode.forgot => 'Reset Password',
                        },
                        style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 16),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (_mode != _Mode.forgot) ...[
                    const Row(children: [
                      Expanded(child: Divider(color: _border)),
                      Text('  OR  ',
                          style: TextStyle(color: Colors.grey, fontSize: 12)),
                      Expanded(child: Divider(color: _border)),
                    ]),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 52,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                            foregroundColor: _ink,
                            side: const BorderSide(color: _border),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(24))),
                        onPressed: _busy ? null : _google,
                        icon: const Icon(Icons.account_circle, color: _ink),
                        label: const Text('Continue with Google',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 15)),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  const SizedBox(height: 8),
                  Center(
                    child: _mode == _Mode.forgot
                        ? InkWell(
                            onTap: () => setState(() => _mode = _Mode.login),
                            child: const Padding(
                              padding: EdgeInsets.all(4),
                              child: Text('Back to Sign In',
                                  style: TextStyle(
                                      color: _ink,
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold)),
                            ),
                          )
                        : Row(mainAxisSize: MainAxisSize.min, children: [
                            Text(
                                _mode == _Mode.login
                                    ? "Don't have account? "
                                    : 'Already have account? ',
                                style: const TextStyle(
                                    color: Colors.grey, fontSize: 14)),
                            InkWell(
                              onTap: () => setState(() => _mode =
                                  _mode == _Mode.login
                                      ? _Mode.signup
                                      : _Mode.login),
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: Text(
                                    _mode == _Mode.login ? 'Sign Up' : 'Sign In',
                                    style: const TextStyle(
                                        color: _ink,
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold)),
                              ),
                            ),
                          ]),
                  ),
                  const SizedBox(height: 24),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
