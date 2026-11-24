import 'dart:async';
import '../../../../widgets/app_icon.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../../auth/presentation/screens/email_verification_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/services/push_service.dart';
import '../../../../core/services/user_service.dart';
import '../../../../core/utils/providers.dart';
import '../../../../core/state/profile_ui_provider.dart';
import '../../../../data/models/profile_ui_config.dart';
import '../../../../data/models/app_model.dart';
import '../../../../data/models/submission_model.dart';
import '../../../../data/models/user_model.dart';
import '../../../../widgets/data_sources_picker.dart';
import '../../../../widgets/store_scaffold.dart';
import '../widgets/edit_profile_sheet.dart';
import '../widgets/people_list_sheet.dart';
import '../../../../theme/palette.dart';
import '../../../../widgets/app_dialog.dart';
import '../../../../widgets/smart_image.dart';
import '../../../../widgets/security_status.dart';
import '../../../../widgets/link_chip.dart';
import '../../../../core/state/perf_settings.dart';
import '../../../orion/presentation/widgets/orion_motion.dart' show Reveal, SpringTap, orionBlob, orionTonal;
import '../../../../core/utils/dispose_later.dart';
import '../../../../widgets/tappable.dart';
import '../../../../core/errors/app_error.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});
  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _busy = false;

  void _toast(String m, {int seconds = 4}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(m), duration: Duration(seconds: seconds)),
    );
  }

  Future<void> _run(Future<void> Function() fn) async {
    setState(() => _busy = true);
    try {
      await fn();
    } on FirebaseAuthException catch (e) {
      _toast(_authMessage(e));
    } catch (e) {
      _toast(friendly(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _authMessage(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-email':
        return 'That e-mail address looks wrong.';
      case 'weak-password':
        return 'Password must be at least 6 characters.';
      case 'email-already-in-use':
        return 'This e-mail already has an account. Try signing in.';
      case 'wrong-password':
      case 'invalid-credential':
      case 'user-not-found':
        return 'Wrong e-mail or password.';
      case 'too-many-requests':
        return 'Too many attempts. Try again later.';
      case 'network-request-failed':
        return 'Network error. Check your connection.';
      default:
        return e.message ?? e.code;
    }
  }

  Future<void> _google() async {
    await _run(() async {
      try {
        final cred = await ref.read(authServiceProvider).signInWithGoogle();
        if (cred == null) {
          _toast('Google sign-in cancelled');
          return;
        }
        unawaited(PushService.onSignedIn());
      } on FirebaseAuthException {
        rethrow;
      } catch (e) {
        final msg = '$e';
        if (msg.contains('ApiException: 10') ||
            msg.contains('DEVELOPER_ERROR')) {
          _toast(
            'Google Sign-In setup incomplete. Add this app\'s SHA-1 in '
            'Firebase Console, enable Google sign-in and download a fresh '
            'google-services.json.',
            seconds: 7,
          );
        } else if (msg.contains('ApiException: 12500')) {
          _toast('Google Sign-In failed. Try again or use e-mail.');
        } else if (msg.toLowerCase().contains('network')) {
          _toast('Network error. Check your connection.');
        } else {
          _toast(msg);
        }
      }
    });
  }

  Future<void> _emailDialog() async {
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    var create = false;
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(create ? 'Create account' : 'Sign in with e-mail'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: emailCtrl,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(labelText: 'E-mail'),
                keyboardType: TextInputType.emailAddress,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: passCtrl,
                decoration: const InputDecoration(labelText: 'Password'),
                obscureText: true,
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: () => setSt(() => create = !create),
                    child: Text(create
                        ? 'I have an account'
                        : 'Create a new account'),
                  ),
                  if (!create)
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, 'reset'),
                      child: const Text('Forgot?'),
                    ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, create ? 'create' : 'in'),
              child: Text(create ? 'Create' : 'Sign in'),
            ),
          ],
        ),
      ),
    );
    final email = emailCtrl.text.trim();
    final pass = passCtrl.text;
    disposeLater(emailCtrl);
    disposeLater(passCtrl);
    if (result == null) return;
    if (email.isEmpty) {
      _toast('Enter your e-mail first.');
      return;
    }
    await _run(() async {
      final auth = ref.read(authServiceProvider);
      if (result == 'reset') {
        await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
        _toast('Password reset link sent to $email');
        return;
      }
      if (pass.isEmpty) {
        _toast('Enter your password.');
        return;
      }
      if (result == 'create') {
        final cred = await auth.registerWithEmail(email, pass);
        try {
          await cred.user?.sendEmailVerification();
        } catch (_) {}
        _toast('Account created. Check your inbox to verify your e-mail.');
      } else {
        await auth.signInWithEmail(email, pass);
      }
      unawaited(PushService.onSignedIn());
      if (!mounted) return;
    });
  }

  Future<void> _becomeDeveloper(UserModel? profile, User user) async {
    final nameCtrl = TextEditingController(
        text: profile?.bestName ?? user.displayName ?? '');
    final ok = await showConfirmDialog(
      context,
      icon: Icons.verified_rounded,
      title: 'Become a Verified Developer',
      message: 'Publish your apps on DarkStore. Choose the name shown on '
          'your apps and developer page.',
      confirmText: 'Continue',
      cancelText: 'Not now',
      content: TextField(
        controller: nameCtrl,
        textCapitalization: TextCapitalization.words,
        style: TextStyle(color: Pal.ink),
        decoration: appFieldDecoration('Developer name'),
      ),
    );
    final name = nameCtrl.text.trim();
    disposeLater(nameCtrl);
    if (ok != true) return;
    if (name.length < 2) {
      _toast('Developer name is too short.');
      return;
    }
    await _run(() async {
      await UserService.instance.patch(user.uid, {
        'isDeveloper': true,
        'developerName': name,
        'devName': name,
        'developer': name,
      });
      _toast('You are now a developer. Add your first app!');
    });
  }

  Future<void> _signOut() async {
    final ok = await showConfirmDialog(
      context,
      icon: Icons.logout_rounded,
      title: 'Sign out?',
      message: 'You will need to sign in again to chat, review apps and '
          'manage your profile.',
      confirmText: 'Sign out',
      cancelText: 'Stay signed in',
      destructive: true,
    );
    if (!ok) return;
    await _run(() => ref.read(authServiceProvider).signOut());
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final isGuest = user == null || user.isAnonymous;
    final profile = user != null
        ? ref.watch(userProfileProvider(user.uid)).valueOrNull
        : null;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: StoreBackground(
        child: SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
            children: [
              Text(ref.tr('set_account'),
                  style: const TextStyle(
                      fontSize: 28, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              Reveal(id: 'profile-hero', index: 0, child: _hero(user, profile, isGuest)),
              const SizedBox(height: 16),
              // Which catalogues the store shows (DarkStore is always on)
              _card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Data sources',
                        style: TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w800, color: Pal.ink)),
                    const SizedBox(height: 3),
                    Text('Choose which apps appear in the store.',
                        style: TextStyle(fontSize: 12.5, color: Pal.sub)),
                    const SizedBox(height: 12),
                    const DataSourcesPicker(),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (_busy)
                const Center(child: CircularProgressIndicator())
              else if (isGuest)
                ..._guestActions()
              else
                ..._memberActions(user, profile),
            ],
          ),
        ),
      ),
    );
  }

  Widget _card({required Widget child, EdgeInsets? padding}) {
    return Container(
      padding: padding ?? const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Pal.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 12),
        ],
      ),
      child: child,
    );
  }

  Widget _hero(User? user, UserModel? profile, bool isGuest) {
    // The admin can restyle this card from the admin panel; no config = the built-in look.
    final cfg = ref.watch(profileUiProvider).valueOrNull ?? const ProfileUiConfig();
    final photo = (profile?.profilePhotoUrl.isNotEmpty ?? false)
        ? profile!.profilePhotoUrl
        : (user?.photoURL ?? '');
    final name = isGuest
        ? (user != null ? 'Guest' : 'Not signed in')
        : (profile?.bestName ?? user?.displayName ?? user?.email ?? 'User');
    final premium = profile?.isPremiumMember == true;
    final isDev = profile?.isDeveloper == true;
    final gold = premium && cfg.premiumBanner;
    final colA = gold ? const Color(0xFFF59E0B) : (cfg.bannerColorA ?? Pal.accent);
    final colB = gold
        ? const Color(0xFFEF6C00)
        : (cfg.bannerColorB ?? Color.lerp(colA, const Color(0xFF6C5CE7), .65)!);
    final top = cfg.hasBanner
        ? (cfg.bannerHeight - cfg.outerSize * .52).clamp(18.0, 400.0).toDouble()
        : 18.0;
    final cross = cfg.centered ? CrossAxisAlignment.center : CrossAxisAlignment.start;
    final rowAlign = cfg.centered ? MainAxisAlignment.center : MainAxisAlignment.start;

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: cfg.cardColor ?? Pal.surface,
        borderRadius: BorderRadius.circular(cfg.cardRadius),
        boxShadow: cfg.cardShadow
            ? [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 18, offset: const Offset(0, 6))]
            : null,
      ),
      child: Stack(children: [
        if (cfg.hasBanner) _banner(cfg, colA, colB),
        Padding(
          padding: EdgeInsets.fromLTRB(18, top, 18, 18),
          child: Column(crossAxisAlignment: cross, children: [
            Tappable(
              radius: BorderRadius.circular(50), label: 'Edit profile',
              onTap: isGuest || user == null
                  ? null
                  : () => showEditProfileSheet(
                        context,
                        ref,
                        uid: user.uid,
                        profile: profile,
                        fallbackName: name,
                        fallbackPhoto: photo,
                      ),
              child: _AvatarRing(photo: photo, name: name, premium: premium, cfg: cfg),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: rowAlign,
              children: [
                Flexible(
                  child: Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: cfg.nameSize, fontWeight: FontWeight.w800, color: cfg.nameColor)),
                ),
                if (cfg.showVerified && profile?.isAdmin == true) ...[
                  const SizedBox(width: 5),
                  Icon(Icons.verified, size: 20, color: Pal.verified),
                ],
              ],
            ),
            if (cfg.tagline.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(cfg.tagline,
                    textAlign: cfg.centered ? TextAlign.center : TextAlign.start,
                    style: TextStyle(color: Pal.accent, fontSize: 13, fontWeight: FontWeight.w600)),
              ),
            if (cfg.showEmail && user?.email != null && user!.email!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(user.email!, style: TextStyle(color: Pal.sub, fontSize: 13)),
              ),
            if (cfg.showBadges) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: cfg.centered ? WrapAlignment.center : WrapAlignment.start,
                children: [
                  if (isGuest) _chip('GUEST', Pal.sub, cfg.badgeStyle),
                  if (isDev) _chip('DEVELOPER', Pal.accent, cfg.badgeStyle),
                  if (premium) _chip('PREMIUM', const Color(0xFFF59E0B), cfg.badgeStyle),
                ],
              ),
            ],
            if (!isGuest && user != null) ..._socialBlock(user, profile, cfg),
          ]),
        ),
      ]),
    );
  }

  Widget _banner(ProfileUiConfig cfg, Color a, Color b) {
    final gradient = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [a, b]);
    final hasImage = cfg.bannerStyle == 'image' && cfg.bannerImage.startsWith('http');
    return SizedBox(
      width: double.infinity,
      height: cfg.bannerHeight,
      child: DecoratedBox(
        decoration: cfg.bannerStyle == 'solid'
            ? BoxDecoration(color: a)
            : BoxDecoration(gradient: gradient),
        child: Stack(fit: StackFit.expand, children: [
          if (hasImage)
            Image.network(
              cfg.bannerImage,
              fit: BoxFit.cover,
              cacheWidth: 720,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
          if (cfg.bannerBlobs && !hasImage) ...[
            Positioned(
              right: -30,
              top: -40,
              width: 150,
              height: 150,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                    color: Colors.white.withOpacity(.12), shape: orionBlob(9, inner: .86)),
              ),
            ),
            Positioned(
              left: -24,
              bottom: -50,
              width: 110,
              height: 110,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                    color: Colors.white.withOpacity(.08), shape: orionBlob(7, inner: .88)),
              ),
            ),
          ],
        ]),
      ),
    );
  }

  /// Count that rolls up to its value.
  Widget _stat(String label, int n, VoidCallback? onTap, String style, {IconData? icon}) {
    final deco = switch (style) {
      'plain' => null,
      'outlined' =>
        BoxDecoration(border: Border.all(color: Pal.line), borderRadius: BorderRadius.circular(18)),
      _ => BoxDecoration(color: Pal.field.withOpacity(.6), borderRadius: BorderRadius.circular(18)),
    };
    return Expanded(
      child: SpringTap(
        radius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: deco,
          child: Column(children: [
            TweenAnimationBuilder<double>(
              tween: Tween(end: n.toDouble()),
              duration: PerfSettings.noAnim.value
                  ? Duration.zero
                  : const Duration(milliseconds: 700),
              curve: Curves.easeOutCubic,
              builder: (context, v, _) => Text('${v.round()}',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(fontSize: 12, color: Pal.sub)),
          ]),
        ),
      ),
    );
  }

  List<Widget> _socialBlock(User user, UserModel? profile, ProfileUiConfig cfg) {
    final followers = ref.watch(followerIdsProvider(user.uid)).valueOrNull ?? const <String>[];
    final following = ref.watch(followingIdsProvider(user.uid)).valueOrNull ?? const <String>[];
    final apps = ref.watch(myAppsProvider).length;
    final rowAlign = cfg.centered ? MainAxisAlignment.center : MainAxisAlignment.start;
    return [
      if (cfg.showStats) ...[
        const SizedBox(height: 16),
        Row(
          children: [
            if (profile?.isDeveloper == true) ...[
              _stat('Apps', apps, null, cfg.statsStyle),
              const SizedBox(width: 8),
            ],
            _stat('Followers', followers.length,
                () => showPeopleListSheet(context, title: 'Followers', uids: followers), cfg.statsStyle),
            const SizedBox(width: 8),
            _stat('Following', following.length,
                () => showPeopleListSheet(context, title: 'Following', uids: following), cfg.statsStyle),
          ],
        ),
      ],
      if (cfg.showBio && (profile?.devBio ?? '').isNotEmpty) ...[
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: Text(profile!.devBio,
              textAlign: cfg.centered ? TextAlign.center : TextAlign.start,
              style: TextStyle(color: Pal.ink, fontSize: 13)),
        ),
      ],
      if (cfg.showLocation && (profile?.devLocation ?? '').isNotEmpty) ...[
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: rowAlign,
          children: [
            Icon(Icons.place_outlined, size: 14, color: Pal.mute),
            const SizedBox(width: 4),
            Flexible(
              child: Text(profile!.devLocation,
                  style: TextStyle(fontSize: 12, color: Pal.mute)),
            ),
          ],
        ),
      ],
      if (cfg.showLinks &&
          ((profile?.devWebsite ?? '').isNotEmpty ||
              (profile?.devGithub ?? '').isNotEmpty)) ...[
        const SizedBox(height: 8),
        LinkChipRow(
          alignment: cfg.centered ? WrapAlignment.center : WrapAlignment.start,
          chips: [
            if (profile!.devWebsite.isNotEmpty)
              LinkChip(url: profile.devWebsite, kind: LinkKind.website),
            if (profile.devGithub.isNotEmpty)
              LinkChip(
                  url: profile.devGithub,
                  kind: LinkKind.github,
                  githubHandle: true),
          ],
        ),
      ],
    ];
  }

  Widget _count(String label, int n, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Column(
          children: [
            Text('$n',
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            Text(label,
                style: TextStyle(fontSize: 12, color: Pal.sub)),
          ],
        ),
      ),
    );
  }

  Widget _chip(String t, Color c, [String style = 'soft']) {
    final solid = style == 'solid';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: solid ? c : (style == 'outlined' ? null : c.withOpacity(0.12)),
        border: style == 'outlined' ? Border.all(color: c, width: 1.2) : null,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(t,
          style: TextStyle(
              fontWeight: FontWeight.w700, fontSize: 11, color: solid ? Colors.white : c)),
    );
  }

  List<Widget> _guestActions() {
    return [
      Material(
        color: Pal.surface,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: _google,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Pal.line),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.g_mobiledata, size: 28, color: Color(0xFF4285F4)),
                SizedBox(width: 8),
                Text('Continue with Google',
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: Pal.ink)),
              ],
            ),
          ),
        ),
      ),
      const SizedBox(height: 10),
      ElevatedButton(
        onPressed: _emailDialog,
        style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
        child: const Text('Sign in with e-mail'),
      ),
      const SizedBox(height: 8),
      Text(ref.tr('set_signin_hint'),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: Pal.mute)),
      const SizedBox(height: 16),
      _tile(Icons.settings_outlined, ref.tr('set_title'),
          () => context.push('/settings')),
    ];
  }

  Widget _group(List<Widget> rows) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(26),
      child: Column(children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const SizedBox(height: 2),
          rows[i],
        ],
      ]),
    );
  }

  Widget _row(IconData icon, String title, VoidCallback onTap,
      {String? sub, Color? color}) {
    final c = color ?? Pal.accent;
    final (bg, fg) = orionTonal(c);
    return Material(
      color: Pal.surface,
      borderRadius: BorderRadius.circular(4),
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
              child: Icon(icon, size: 20, color: fg),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title,
                    style: TextStyle(
                        color: color ?? Pal.ink, fontSize: 16, fontWeight: FontWeight.w600)),
                if (sub != null)
                  Text(sub, style: TextStyle(color: Pal.sub, fontSize: 12.5)),
              ]),
            ),
            Icon(Icons.chevron_right_rounded, color: Pal.mute),
          ]),
        ),
      ),
    );
  }

  /// Developer overview: what is live, what is being checked, what needs you.
  Widget _devDashboard() {
    final apps = ref.watch(myAppsProvider);
    final subs = ref.watch(mySubmissionsProvider).valueOrNull ?? const <SubmissionModel>[];
    final live = apps.where((a) => a.isApproved && !a.isSuspended).length;
    final review = subs.where((s) => s.isPending).length;
    final attention = subs.where((s) => s.isRejected).length +
        apps.where((a) => a.isSuspended).length;
    Widget cell(String label, int n, Color c, IconData i) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
                color: c.withOpacity(.10), borderRadius: BorderRadius.circular(18)),
            child: Column(children: [
              Icon(i, size: 18, color: c),
              const SizedBox(height: 4),
              TweenAnimationBuilder<double>(
                tween: Tween(end: n.toDouble()),
                duration: const Duration(milliseconds: 650),
                curve: Curves.easeOutCubic,
                builder: (context, v, _) => Text('${v.round()}',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: c)),
              ),
              Text(label, style: TextStyle(fontSize: 11.5, color: Pal.sub)),
            ]),
          ),
        );
    return _card(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Text('Developer dashboard',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const Spacer(),
          TextButton.icon(
            onPressed: () => context.push('/submit'),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('New app'),
          ),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          cell('Live', live, const Color(0xFF22C55E), Icons.check_circle_rounded),
          const SizedBox(width: 8),
          cell('In review', review, const Color(0xFFF59E0B), Icons.hourglass_top_rounded),
          const SizedBox(width: 8),
          cell('Needs you', attention, const Color(0xFFEF4444), Icons.error_outline_rounded),
        ]),
      ]),
    );
  }

  List<Widget> _memberActions(User user, UserModel? profile) {
    final isDev = profile?.isDeveloper == true;
    final verified = user.emailVerified ||
        profile?.isEmailVerified == true ||
        user.providerData.any((p) => p.providerId == 'google.com');
    var n = 1;
    Widget stage(String id, Widget w) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Reveal(id: 'profile-$id', index: n++, child: w),
        );
    return [
      if (!verified)
        stage(
          'verify',
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Pal.field,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(children: [
              Icon(Icons.mark_email_unread_outlined, color: Pal.warning),
              const SizedBox(width: 10),
              Expanded(
                child: Text('Your e-mail is not verified yet.',
                    style: TextStyle(fontWeight: FontWeight.w600, color: Pal.ink)),
              ),
              TextButton(
                onPressed: () => showEmailVerificationPopup(context),
                child: const Text('Verify'),
              ),
            ]),
          ),
        ),
      if (isDev) stage('dash', _devDashboard()),
      if (isDev) stage('apps', _myApps()),
      stage(
        'account',
        _group([
          _row(Icons.edit_rounded, 'Edit profile', () {
            final photo = (profile?.profilePhotoUrl.isNotEmpty ?? false)
                ? profile!.profilePhotoUrl
                : (user.photoURL ?? '');
            showEditProfileSheet(context, ref,
                uid: user.uid,
                profile: profile,
                fallbackName: user.displayName ?? '',
                fallbackPhoto: photo);
          }, sub: 'Name, photo, bio and links'),
          if (!isDev)
            _row(Icons.verified_rounded, 'Become a Verified Developer',
                () => _becomeDeveloper(profile, user),
                sub: 'Publish your own apps')
          else
            _row(Icons.add_circle_rounded, 'Add new app', () => context.push('/submit'),
                sub: 'Scanned automatically before it goes live'),
          _row(Icons.card_giftcard_rounded, 'Referral & premium',
              () => context.push('/referral'), sub: 'Invite friends, earn Premium'),
        ]),
      ),
      stage(
        'app',
        _group([
          _row(Icons.notifications_rounded, ref.tr('notif_title'),
              () => context.push('/notifications')),
          _row(Icons.settings_rounded, ref.tr('set_title'), () => context.push('/settings')),
        ]),
      ),
      stage(
        'out',
        _group([
          _row(Icons.logout_rounded, 'Sign out', _signOut, color: const Color(0xFFE17055)),
        ]),
      ),
    ];
  }

  Widget _myApps() {
    final apps = ref.watch(myAppsProvider);
    final subs = ref.watch(mySubmissionsProvider).valueOrNull ?? const <SubmissionModel>[];
    final waiting = subs.where((s) => !s.isApproved).toList();
    final loading = ref.watch(allAppsProvider).isLoading ||
        ref.watch(mySubmissionsProvider).isLoading;
    if (apps.isEmpty && waiting.isEmpty && loading) {
      // still loading: do not claim "no apps" for a moment
      return const SizedBox(height: 56);
    }
    if (apps.isEmpty && waiting.isEmpty) {
      return _card(
        child: Text('You have not published any apps yet.',
            style: TextStyle(color: Pal.sub)),
      );
    }
    return _card(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('My apps',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 8),
          for (final a in apps) _appRow(a),
          for (final s in waiting)
            Padding(
              padding: const EdgeInsets.only(bottom: 10, top: 4),
              child: SecurityStatusCard(sub: s, compact: true),
            ),
        ],
      ),
    );
  }

  Widget _statusPill(String text, Color c) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: c.withOpacity(0.12),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(text,
            style: TextStyle(
                color: c, fontSize: 11, fontWeight: FontWeight.w700)),
      );

  Widget _appRow(AppModel a) {
    final suspended = a.isSuspended;
    final approved = a.isApproved && !suspended;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: a.logo.startsWith('http')
                ? AppIcon(url: a.logo, size: 44, radius: 10)
                : const SizedBox(width: 44, height: 44),
          ),
          title: Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text('v${a.version}'),
          onTap: () => context.push('/app/${a.id}'),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _statusPill(
                suspended
                    ? 'Suspended'
                    : (a.isOnHold
                        ? 'On hold'
                        : (a.isUpcoming
                            ? 'Upcoming'
                            : (approved ? 'Approved' : 'Pending'))),
                suspended
                    ? Pal.danger
                    : (a.isOnHold
                        ? const Color(0xFF64748B)
                        : (a.isUpcoming
                            ? const Color(0xFF9C27B0)
                            : (approved
                                ? Pal.success
                                : const Color(0xFFF59E0B)))),
              ),
              PopupMenuButton<String>(
                tooltip: 'Manage',
                icon: const Icon(Icons.more_vert, size: 20),
                onSelected: (v) {
                  if (v == 'edit') {
                    context.push('/submit?update=${a.id}&mode=edit');
                  } else if (v == 'update') {
                    context.push('/submit?update=${a.id}');
                  } else if (v == 'hold') {
                    _holdDialog(a);
                  } else if (v == 'resume') {
                    _resumeApp(a);
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'edit',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.edit_rounded),
                      title: Text('Edit app details'),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'update',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.system_update_alt),
                      title: Text('Send a new build'),
                    ),
                  ),
                  if (approved && !a.isOnHold)
                    const PopupMenuItem(
                      value: 'hold',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.pause_circle_outline),
                        title: Text('Put on hold'),
                      ),
                    ),
                  if (a.isOnHold && !suspended)
                    const PopupMenuItem(
                      value: 'resume',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.play_circle_outline),
                        title: Text('Publish again'),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        if (a.isOnHold && !suspended)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              a.holdReason.isNotEmpty
                  ? 'Hidden from the store — ${a.holdReason}'
                  : 'Hidden from the store. Your data is kept; tap ⋮ › Publish again any time.',
              style: TextStyle(color: Pal.sub, fontSize: 12),
            ),
          ),
        if (suspended && a.suspensionReason.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('Suspended: ${a.suspensionReason}',
                style: const TextStyle(color: Colors.red, fontSize: 12)),
          ),
      ],
    );
  }

  Future<void> _holdDialog(AppModel a) async {
    final reason = TextEditingController();
    final ok = await showConfirmDialog(
      context,
      icon: Icons.pause_circle_filled_rounded,
      title: 'Put "${a.name}" on hold?',
      message: 'The app is hidden from the store and can no longer be '
          'downloaded. Nothing is deleted — your app data, ratings and '
          'reviews stay saved, and you can publish it again whenever you '
          'want.',
      confirmText: 'Put on hold',
      content: TextField(
        controller: reason,
        maxLength: 300,
        maxLines: 2,
        style: TextStyle(color: Pal.ink),
        decoration: appFieldDecoration('Reason (optional)'),
      ),
    );
    final text = reason.text;
    disposeLater(reason);
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(extraDatasourceProvider)
          .setAppHold(appId: a.id, hold: true, reason: text);
      messenger.showSnackBar(
          SnackBar(content: Text('${a.name} is now on hold')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not hold app: ${friendly(e)}')));
    }
  }

  Future<void> _resumeApp(AppModel a) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(extraDatasourceProvider)
          .setAppHold(appId: a.id, hold: false);
      messenger.showSnackBar(
          SnackBar(content: Text('${a.name} is published again')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not publish: ${friendly(e)}')));
    }
  }

  Widget _tile(IconData icon, String title, VoidCallback onTap, {Color? color}) {
    return _group([_row(icon, title, onTap, color: color)]);
  }
}

/// Avatar with a ring: a slowly turning gold ring for Premium, a clean white ring for
/// everyone else (the admin can change the shape, size and ring). The picture goes
/// through the shared image pipeline.
class _AvatarRing extends StatefulWidget {
  final String photo;
  final String name;
  final bool premium;
  final ProfileUiConfig cfg;
  const _AvatarRing(
      {required this.photo, required this.name, required this.premium, required this.cfg});

  @override
  State<_AvatarRing> createState() => _AvatarRingState();
}

class _AvatarRingState extends State<_AvatarRing> with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  /// Only the round premium ring turns; other shapes keep a still gold ring.
  bool get _spins =>
      widget.premium && widget.cfg.ringStyle == 'auto' && widget.cfg.avatarShape == 'circle';

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(seconds: 6));
    if (_spins && !PerfSettings.calm) _c.repeat();
  }

  @override
  void didUpdateWidget(covariant _AvatarRing old) {
    super.didUpdateWidget(old);
    if (_spins && !PerfSettings.calm) {
      if (!_c.isAnimating) _c.repeat();
    } else {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cfg = widget.cfg;
    final s = cfg.avatarSize;
    final mid = s + 8;
    final outer = cfg.outerSize;
    final circle = cfg.avatarShape == 'circle';
    double radius(double size) => cfg.avatarShape == 'square' ? size * .12 : size * .3;
    BoxDecoration deco(double size,
            {Color? color, Gradient? gradient, List<BoxShadow>? shadow}) =>
        BoxDecoration(
          shape: circle ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: circle ? null : BorderRadius.circular(radius(size)),
          color: color,
          gradient: gradient,
          boxShadow: shadow,
        );

    final photo = widget.photo.startsWith('http')
        ? ClipRRect(
            borderRadius: BorderRadius.circular(circle ? s / 2 : radius(s)),
            child: SmartImage(widget.photo, name: widget.name, width: s, height: s))
        : Container(
            width: s,
            height: s,
            decoration: deco(s, color: Pal.tint),
            child: Icon(Icons.person, size: s * .5, color: Pal.accent),
          );

    const goldColors = [Color(0xFFFFD54F), Color(0xFFF59E0B), Color(0xFFEF6C00), Color(0xFFFFD54F)];
    Widget? ring;
    switch (cfg.ringStyle) {
      case 'none':
        ring = null;
        break;
      case 'accent':
        ring = Container(width: outer, height: outer, decoration: deco(outer, color: Pal.accent));
        break;
      case 'color':
        ring = Container(
            width: outer,
            height: outer,
            decoration: deco(outer, color: cfg.ringColor ?? Pal.accent));
        break;
      default: // auto
        if (widget.premium) {
          final gold = Container(
            width: outer,
            height: outer,
            decoration: circle
                ? const BoxDecoration(shape: BoxShape.circle, gradient: SweepGradient(colors: goldColors))
                : deco(outer, gradient: const LinearGradient(colors: goldColors)),
          );
          ring = circle ? RotationTransition(turns: _c, child: gold) : gold;
        } else {
          ring = Container(
            width: outer,
            height: outer,
            decoration: deco(outer,
                color: Pal.surface,
                shadow: [BoxShadow(color: Colors.black.withOpacity(.12), blurRadius: 14)]),
          );
        }
    }
    return SizedBox(
      width: outer,
      height: outer,
      child: Stack(alignment: Alignment.center, children: [
        if (ring != null) ring,
        Container(
          width: mid,
          height: mid,
          padding: const EdgeInsets.all(4),
          decoration: deco(mid,
              color: Pal.surface,
              shadow: ring == null
                  ? [BoxShadow(color: Colors.black.withOpacity(.12), blurRadius: 14)]
                  : null),
          child: photo,
        ),
      ]),
    );
  }
}
