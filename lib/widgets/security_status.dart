import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/services/security_api.dart';
import '../core/state/perf_settings.dart';
import '../core/state/security_providers.dart';
import '../data/models/submission_model.dart';
import '../features/orion/presentation/widgets/orion_motion.dart' show SpringTap;
import '../theme/palette.dart';
import 'app_icon.dart';
import 'tappable.dart';

const Color _green = Color(0xFF22C55E);
const Color _amber = Color(0xFFF59E0B);
const Color _red = Color(0xFFEF4444);

/// The same three signal colours, for the full report page.
const Color secGreen = _green;
const Color secAmber = _amber;
const Color secRed = _red;

/// How one backend state is shown: colour, icon, headline and a plain sentence.
class SecVisual {
  final String title;
  final String body;
  final Color color;
  final IconData icon;
  const SecVisual(this.title, this.body, this.color, this.icon);
}

SecVisual secVisual(SecState s) {
  switch (s) {
    case SecState.notStarted:
      return SecVisual('Waiting to start', 'The security check has not started yet.', Pal.mute, Icons.hourglass_empty_rounded);
    case SecState.received:
      return SecVisual('In the queue', 'Your APK is in line for the security check.', Pal.accent, Icons.inbox_rounded);
    case SecState.downloading:
      return SecVisual('Downloading your APK', 'DarkStore is fetching the file from your link.', Pal.accent, Icons.cloud_download_rounded);
    case SecState.analyzing:
      return SecVisual('Analysing the app', 'Checking the signature, package details and permissions.', Pal.accent, Icons.manage_search_rounded);
    case SecState.virusTotal:
      return SecVisual('Malware scan', 'Waiting for the VirusTotal result. This can take a few minutes.', Pal.accent, Icons.shield_moon_rounded);
    case SecState.quarantined:
      return const SecVisual('Needs a human review', 'A reviewer has to look at this before it can be published.', _amber, Icons.pause_circle_rounded);
    case SecState.approved:
      return const SecVisual('Approved', 'It passed the checks. Publishing starts next.', _green, Icons.verified_rounded);
    case SecState.publishing:
      return SecVisual('Publishing', 'Uploading the release so it can be downloaded.', Pal.accent, Icons.rocket_launch_rounded);
    case SecState.published:
      return const SecVisual('Published', 'Live in DarkStore.', _green, Icons.check_circle_rounded);
    case SecState.publishFailed:
      return const SecVisual('Publishing failed', 'The app was approved but the upload failed. An admin can retry it.', _red, Icons.cloud_off_rounded);
    case SecState.rejected:
      return const SecVisual('Rejected', 'It did not pass a mandatory check.', _red, Icons.gpp_bad_rounded);
    case SecState.scanFailed:
      return const SecVisual('The check could not finish', 'This is not a clean result. Try Rescan in a moment.', _red, Icons.sync_problem_rounded);
    case SecState.unknown:
      return SecVisual('Status unknown', 'The service sent a status this version does not know.', Pal.mute, Icons.help_outline_rounded);
  }
}

String _ago(DateTime? t) {
  if (t == null) return '';
  final d = DateTime.now().difference(t);
  if (d.inSeconds < 45) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
}

// ───────────────────────── animated pipeline ─────────────────────────

/// Six steps (Received, Download, Analysis, Malware scan, Review, Publish) with
/// a pulsing ring on the live step, a light sweep along the line that leads to
/// it, check marks that pop in and a red cross where a check failed.
class SecurityPipeline extends StatefulWidget {
  final SecState state;

  /// Which step a failure belongs to (from the report), else a sensible default.
  final int? failedHint;
  final bool compact;
  const SecurityPipeline(
      {super.key, required this.state, this.failedHint, this.compact = false});

  @override
  State<SecurityPipeline> createState() => _SecurityPipelineState();
}

class _SecurityPipelineState extends State<SecurityPipeline>
    with SingleTickerProviderStateMixin {
  static const _labels = ['Received', 'Download', 'Analysis', 'Malware scan', 'Review', 'Publish'];
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1700));
    if (!PerfSettings.calm) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  ({int done, int? active, int? failed}) _pos() {
    final h = widget.failedHint;
    switch (widget.state) {
      case SecState.notStarted:
      case SecState.unknown:
        return (done: 0, active: null, failed: null);
      case SecState.received:
        return (done: 0, active: 0, failed: null);
      case SecState.downloading:
        return (done: 1, active: 1, failed: null);
      case SecState.analyzing:
        return (done: 2, active: 2, failed: null);
      case SecState.virusTotal:
        return (done: 3, active: 3, failed: null);
      case SecState.quarantined:
        return (done: 4, active: 4, failed: null);
      case SecState.approved:
      case SecState.publishing:
        return (done: 5, active: 5, failed: null);
      case SecState.published:
        return (done: 6, active: null, failed: null);
      case SecState.rejected:
        final f = h ?? 4;
        return (done: f, active: null, failed: f);
      case SecState.scanFailed:
        final f = h ?? 3;
        return (done: f, active: null, failed: f);
      case SecState.publishFailed:
        return (done: 5, active: null, failed: 5);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _pos();
    final size = widget.compact ? 24.0 : 32.0;
    final amber = widget.state == SecState.quarantined;
    final allGreen = widget.state == SecState.published;
    final doneColor = allGreen ? _green : Pal.accent;
    final liveColor = amber ? _amber : Pal.accent;

    Widget node(int i) {
      final isDone = i < p.done && i != p.failed;
      final isFailed = i == p.failed;
      final isActive = i == p.active;
      Color fill;
      Widget icon;
      if (isFailed) {
        fill = _red;
        icon = const Icon(Icons.close_rounded, key: ValueKey('x'), size: 16, color: Colors.white);
      } else if (isDone) {
        fill = doneColor;
        icon = const Icon(Icons.check_rounded, key: ValueKey('ok'), size: 17, color: Colors.white);
      } else if (isActive) {
        fill = liveColor;
        icon = amber
            ? const Icon(Icons.pause_rounded, key: ValueKey('pause'), size: 17, color: Colors.white)
            : const SizedBox(
                key: ValueKey('spin'),
                width: 15,
                height: 15,
                child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
              );
      } else {
        fill = Colors.transparent;
        icon = Container(
          key: const ValueKey('dot'),
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: Pal.line, shape: BoxShape.circle),
        );
      }
      final circle = AnimatedContainer(
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutBack,
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: fill,
          shape: BoxShape.circle,
          border: Border.all(
              color: (isDone || isActive || isFailed) ? Colors.transparent : Pal.line,
              width: 1.6),
        ),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
          child: icon,
        ),
      );
      Widget shown = circle;
      if (isActive && !PerfSettings.calm) {
        shown = AnimatedBuilder(
          animation: _c,
          builder: (context, child) {
            final pulse = (math.sin(_c.value * 2 * math.pi) + 1) / 2;
            return Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
              Container(
                width: size + 10 * pulse,
                height: size + 10 * pulse,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: liveColor.withOpacity(.20 * (1 - pulse)),
                ),
              ),
              child!,
            ]);
          },
          child: circle,
        );
      }
      return SizedBox(
        width: size,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(height: size, child: Center(child: shown)),
          if (!widget.compact) ...[
            const SizedBox(height: 6),
            OverflowBox(
              maxWidth: 66,
              minWidth: 66,
              child: AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 250),
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 11,
                    height: 1.15,
                    fontWeight: (isActive || isFailed) ? FontWeight.w800 : FontWeight.w500,
                    color: isFailed
                        ? _red
                        : (isActive ? liveColor : (isDone ? Pal.ink : Pal.mute))),
                child: Text(_labels[i], maxLines: 2),
              ),
            ),
          ],
        ]),
      );
    }

    Widget link(int i) {
      // line between step i and i+1
      double target;
      Color color = doneColor;
      var sweep = false;
      if (i + 1 < p.done && (i + 1) != p.failed) {
        target = 1;
      } else if (p.failed != null && i + 1 == p.failed) {
        target = 1;
        color = _red;
      } else if (p.active != null && i + 1 == p.active) {
        target = 1;
        color = liveColor;
        sweep = true;
      } else if (i + 1 < p.done) {
        target = 1;
      } else {
        target = 0;
      }
      return Expanded(
        child: Padding(
          padding: EdgeInsets.only(top: (size - 3) / 2),
          child: SizedBox(
            height: 3,
            child: Stack(children: [
              Container(
                  decoration: BoxDecoration(
                      color: Pal.line, borderRadius: BorderRadius.circular(2))),
              TweenAnimationBuilder<double>(
                tween: Tween(end: target),
                duration: const Duration(milliseconds: 600),
                curve: Curves.easeOutCubic,
                builder: (context, v, _) => FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: v.clamp(0.0, 1.0),
                  child: Container(
                      decoration: BoxDecoration(
                          color: color, borderRadius: BorderRadius.circular(2))),
                ),
              ),
              if (sweep && !PerfSettings.calm)
                AnimatedBuilder(
                  animation: _c,
                  builder: (context, _) => Align(
                    alignment: Alignment(-1 + 2 * _c.value, 0),
                    child: Container(
                      width: 14,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(2),
                        gradient: LinearGradient(colors: [
                          Colors.white.withOpacity(0),
                          Colors.white.withOpacity(.85),
                          Colors.white.withOpacity(0),
                        ]),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      );
    }

    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (var i = 0; i < 6; i++) ...[
        node(i),
        if (i < 5) link(i),
      ],
    ]);
  }
}

// ───────────────────────── status card ─────────────────────────

/// Session memory: a pending submission that the backend has never seen is
/// started once (older submissions, or a start that failed earlier).
final Set<String> _kicked = {};

/// One submission with its live security status. Without a configured backend
/// it falls back to the plain Pending / Approved / Rejected line.
class SecurityStatusCard extends ConsumerWidget {
  final SubmissionModel sub;
  final VoidCallback? onWithdraw;
  final bool compact;
  const SecurityStatusCard(
      {super.key, required this.sub, this.onWithdraw, this.compact = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!SecurityApi.enabled) return _PlainCard(sub: sub, onWithdraw: onWithdraw);

    ref.listen<AsyncValue<SecurityStatus>>(securityStatusProvider(sub.id), (prev, next) {
      final st = next.valueOrNull;
      if (st != null &&
          st.state == SecState.notStarted &&
          sub.isPending &&
          _kicked.add(sub.id)) {
        SecurityApi.process(sub.id)
            .then((_) => ref.invalidate(securityStatusProvider(sub.id)))
            .catchError((Object _) {});
      }
    });

    final async = ref.watch(securityStatusProvider(sub.id));
    return async.when(
      loading: () => _shell(context, ref, null, loading: true),
      error: (e, _) => _shell(context, ref, null, error: e),
      data: (st) => (st.state == SecState.notStarted && !sub.isPending)
          ? _PlainCard(sub: sub, onWithdraw: onWithdraw) // older submission, never scanned
          : _shell(context, ref, st),
    );
  }

  Widget _shell(BuildContext context, WidgetRef ref, SecurityStatus? st,
      {bool loading = false, Object? error}) {
    final state = st?.state ?? SecState.unknown;
    final v = secVisual(state);
    final headline = loading
        ? 'Checking the status…'
        : (error != null ? 'Status unavailable' : v.title);
    final body = loading
        ? ''
        : (error != null
            ? '$error'
            : (state == SecState.published
                ? v.body
                // The backend's summary is cut at ~140 characters; the full first reason fits the card better.
                : (st!.reasons.isNotEmpty
                    ? (st.reasons.length == 1
                        ? st.reasons.first
                        : '${st.reasons.first}  (+${st.reasons.length - 1} more, tap Details)')
                    : (st.summary.isNotEmpty ? st.summary : v.body))));
    final color = error != null ? Pal.mute : v.color;

    return SpringTap(
      radius: BorderRadius.circular(22),
      onTap: st == null ? null : () => showSecurityDetails(context, sub),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOut,
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
        decoration: BoxDecoration(
          color: Pal.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: color.withOpacity(.35)),
          boxShadow: [BoxShadow(color: color.withOpacity(.10), blurRadius: 16, offset: const Offset(0, 6))],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            AppIcon(url: sub.logo, size: 46, radius: 12, name: sub.name),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(sub.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Pal.ink, fontSize: 16, fontWeight: FontWeight.w800)),
                Text(
                    'v${sub.version}${sub.sizeLabel.isEmpty ? '' : ' · ${sub.sizeLabel}'}${sub.isUpdateSubmission ? ' · update' : ''}',
                    style: TextStyle(color: Pal.sub, fontSize: 12.5)),
              ]),
            ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              transitionBuilder: (c, a) => FadeTransition(
                  opacity: a, child: ScaleTransition(scale: Tween(begin: .85, end: 1.0).animate(a), child: c)),
              child: Container(
                key: ValueKey(headline),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                    color: color.withOpacity(.13), borderRadius: BorderRadius.circular(12)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(error != null ? Icons.cloud_off_rounded : v.icon, size: 14, color: color),
                  const SizedBox(width: 5),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 120),
                    child: Text(headline,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w800)),
                  ),
                ]),
              ),
            ),
          ]),
          if (!compact && error == null) ...[
            const SizedBox(height: 16),
            SecurityPipeline(state: state, compact: false),
          ] else if (error == null) ...[
            const SizedBox(height: 12),
            SecurityPipeline(state: state, compact: true),
          ],
          AnimatedSize(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: body.isEmpty
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(body,
                        maxLines: compact ? 2 : 4,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Pal.sub, fontSize: 13, height: 1.35)),
                  ),
          ),
          Row(children: [
            if (error != null)
              TextButton.icon(
                onPressed: () => ref.invalidate(securityStatusProvider(sub.id)),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Try again'),
              )
            else if (st != null)
              TextButton.icon(
                onPressed: () => showSecurityDetails(context, sub),
                icon: const Icon(Icons.fact_check_outlined, size: 18),
                label: const Text('Details'),
              ),
            const Spacer(),
            if (st?.updatedAt != null)
              Text(_ago(st!.updatedAt), style: TextStyle(color: Pal.mute, fontSize: 11.5)),
            if (onWithdraw != null && sub.isPending)
              TextButton(
                onPressed: onWithdraw,
                child: Text('Withdraw', style: TextStyle(color: Pal.sub)),
              ),
          ]),
        ]),
      ),
    );
  }
}

/// No security backend configured: the plain review status.
class _PlainCard extends StatelessWidget {
  final SubmissionModel sub;
  final VoidCallback? onWithdraw;
  const _PlainCard({required this.sub, this.onWithdraw});

  @override
  Widget build(BuildContext context) {
    final c = sub.isApproved ? _green : (sub.isRejected ? _red : _amber);
    final label = sub.isApproved ? 'Approved' : (sub.isRejected ? 'Rejected' : 'In review');
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Pal.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: c.withOpacity(.3)),
      ),
      child: Row(children: [
        AppIcon(url: sub.logo, size: 46, radius: 12, name: sub.name),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(sub.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Pal.ink, fontSize: 16, fontWeight: FontWeight.w800)),
            Text(
                sub.isRejected && sub.feedback.isNotEmpty
                    ? sub.feedback
                    : 'v${sub.version}${sub.sizeLabel.isEmpty ? '' : ' · ${sub.sizeLabel}'}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Pal.sub, fontSize: 12.5)),
          ]),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
              color: c.withOpacity(.13), borderRadius: BorderRadius.circular(12)),
          child: Text(label,
              style: TextStyle(color: c, fontSize: 11.5, fontWeight: FontWeight.w800)),
        ),
        if (onWithdraw != null && sub.isPending)
          TextButton(onPressed: onWithdraw, child: const Text('Withdraw')),
      ]),
    );
  }
}

// ───────────────────────── shared wording for checks ─────────────────────────

/// failure = blocks publishing, review = an admin must look, warning = only a note (the app can still be approved).
({String label, Color color, IconData icon, int rank}) secCheckSev(String severity) {
  final s = severity.toLowerCase();
  if (s.startsWith('fail')) return (label: 'Blocking', color: _red, icon: Icons.block_rounded, rank: 0);
  if (s.startsWith('rev')) return (label: 'Needs review', color: _amber, icon: Icons.pause_circle_outline_rounded, rank: 1);
  return (label: 'Note', color: Pal.accent, icon: Icons.info_outline_rounded, rank: 2);
}

String secCheckTitle(String code) {
  switch (code) {
    case 'invalid_apk':
      return 'The file is not a valid APK';
    case 'download_failed':
      return 'The APK could not be downloaded';
    case 'package_name_format':
      return 'Package name is not valid';
    case 'package_name_match':
      return 'Package name differs from the form';
    case 'package_owner':
      return 'This package belongs to another developer';
    case 'version_name_match':
      return 'Version name differs from the APK';
    case 'version_code_match':
      return 'Version code differs from the APK';
    case 'version_code_increase':
      return 'Version code is not higher than the live one';
    case 'version_code_present':
      return 'The APK has no version code';
    case 'signature_valid':
      return 'Signature check';
    case 'signing_identity':
      return 'Signing certificate';
    case 'release_signing_key':
      return 'Public test / debug signing key';
    case 'not_debuggable':
      return 'Debuggable build';
    case 'not_test_only':
      return 'Test-only build';
    case 'virustotal_detections':
    case 'virustotal_confirmed_malware':
      return 'Malware scan result';
    case 'virustotal_report':
      return 'Malware scan report';
    case 'permission_risk':
      return 'Risky permissions';
    default:
      final t = code.replaceAll('_', ' ');
      return t.isEmpty ? 'Check' : t[0].toUpperCase() + t.substring(1);
  }
}

/// A short, practical next step for each kind of finding ('' = nothing useful to add).
String secCheckAdvice(String code) {
  switch (code) {
    case 'invalid_apk':
      return 'Build the APK again and make sure the link opens the .apk file itself, not a web page.';
    case 'download_failed':
      return 'Check that the link is public and downloads the APK directly, then press Scan again.';
    case 'package_name_match':
      return 'Use the same package name that is inside the APK (its applicationId).';
    case 'package_owner':
      return 'Submit it from the account that first published the app, or contact an administrator.';
    case 'version_name_match':
    case 'version_code_match':
      return 'Nothing is required. The store shows the version declared inside the APK.';
    case 'version_code_increase':
      return 'Nothing is required to be approved. Raise the version code if phones that have the old build should be offered this one as an update.';
    case 'signature_valid':
      return 'Sign the APK with your own key (Android Studio or apksigner) and submit it again.';
    case 'signing_identity':
      return 'Sign with the same key as your earlier version. If you lost it, contact an administrator.';
    case 'release_signing_key':
      return 'A public test/debug key does not identify you. Sign release builds with your own key.';
    case 'not_debuggable':
      return 'Build the release variant (debuggable off) for the public.';
    case 'not_test_only':
      return 'Remove android:testOnly from the manifest and rebuild.';
    case 'virustotal_detections':
      return 'Open the VirusTotal report and see which engines flagged it. A few detections on a clean app are often false positives.';
    case 'virustotal_confirmed_malware':
      return 'Remove the flagged code or library, rebuild, and submit again.';
    case 'permission_risk':
      return 'Remove permissions the app does not need, and explain sensitive ones in the description.';
    default:
      return '';
  }
}

IconData secCheckIcon(String code) {
  if (code.startsWith('virustotal')) return Icons.shield_moon_rounded;
  if (code.startsWith('version')) return Icons.numbers_rounded;
  if (code == 'package_owner') return Icons.person_off_outlined;
  if (code.startsWith('package')) return Icons.inventory_2_outlined;
  if (code.startsWith('signature') || code == 'signing_identity' || code == 'release_signing_key') return Icons.key_rounded;
  if (code == 'permission_risk') return Icons.privacy_tip_outlined;
  if (code == 'download_failed') return Icons.cloud_off_rounded;
  if (code == 'not_debuggable') return Icons.bug_report_outlined;
  return Icons.error_outline_rounded;
}

// ───────────────────────── details sheet ─────────────────────────

Future<void> showSecurityDetails(BuildContext context, SubmissionModel sub) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: true,
    backgroundColor: Pal.surface,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (_) => _SecuritySheet(sub: sub),
  );
}

class _SecuritySheet extends ConsumerStatefulWidget {
  final SubmissionModel sub;
  const _SecuritySheet({required this.sub});
  @override
  ConsumerState<_SecuritySheet> createState() => _SecuritySheetState();
}

class _SecuritySheetState extends ConsumerState<_SecuritySheet> {
  bool _rescanning = false;

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _rescan() async {
    setState(() => _rescanning = true);
    try {
      await SecurityApi.rescan(widget.sub.id);
      ref.invalidate(securityStatusProvider(widget.sub.id));
      _toast('A new security check was started.');
    } on SecurityApiException catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _rescanning = false);
    }
  }

  /// Closes this sheet and opens the full report page (every check, app facts, permissions,
  /// certificate, malware scan and timeline), so nothing has to be copied out to be read.
  void _openFullReport() {
    final router = GoRouter.of(context);
    final id = widget.sub.id;
    Navigator.of(context).pop();
    router.push('/security/$id');
  }

  Widget _appear(int i, Widget child) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Duration(milliseconds: 320 + i * 70),
        curve: Curves.easeOutCubic,
        builder: (context, v, c) => Opacity(
          opacity: v,
          child: Transform.translate(offset: Offset(0, 14 * (1 - v)), child: c),
        ),
        child: child,
      );

  Widget _section(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
        child: Text(t,
            style: TextStyle(color: Pal.accentText, fontSize: 13, fontWeight: FontWeight.w800)),
      );

  @override
  Widget build(BuildContext context) {
    final id = widget.sub.id;
    final status = ref.watch(securityStatusProvider(id));
    final report = ref.watch(securityReportProvider(id));
    final st = status.valueOrNull;
    final rep = report.valueOrNull;
    final state = st?.state ?? SecState.unknown;
    final v = secVisual(state);

    // One plain scroll view that is only as tall as its content (capped at 90% of the screen).
    // The old nested DraggableScrollableSheet could be dragged to a half-height "minimized" state
    // and left an empty, endlessly scrollable white area under short content.
    final maxH = MediaQuery.sizeOf(context).height * .9;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxH),
      child: ListView(
        shrinkWrap: true,
        physics: const ClampingScrollPhysics(),
        padding: EdgeInsets.fromLTRB(20, 10, 20, 32 + MediaQuery.paddingOf(context).bottom),
        children: [
          Center(
            child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(color: Pal.line, borderRadius: BorderRadius.circular(4))),
          ),
          const SizedBox(height: 16),
          _appear(
            0,
            Row(children: [
              AppIcon(url: widget.sub.logo, size: 56, radius: 14, name: widget.sub.name),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(widget.sub.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Pal.ink, fontSize: 20, fontWeight: FontWeight.w800)),
                  Text('${widget.sub.packageName} · v${widget.sub.version}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Pal.sub, fontSize: 13)),
                ]),
              ),
              IconButton(
                tooltip: 'Open the full report',
                onPressed: st == null ? null : _openFullReport,
                icon: Icon(Icons.open_in_full_rounded, color: Pal.sub),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          _appear(
            1,
            AnimatedContainer(
              duration: const Duration(milliseconds: 450),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [v.color.withOpacity(.20), v.color.withOpacity(.06)],
                ),
              ),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 350),
                  transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                  child: Container(
                    key: ValueKey(state),
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(color: v.color.withOpacity(.16), shape: BoxShape.circle),
                    child: Icon(v.icon, color: v.color, size: 26),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: Column(
                      key: ValueKey('${state.name}${st?.summary}'),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(v.title,
                            style: TextStyle(color: Pal.ink, fontSize: 18, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        // The backend's one-line summary cuts long reasons short ("…(+1 more)"); when the full
                        // reasons are listed below, this card only says what the state means.
                        Text(
                            (st != null && st.reasons.isEmpty && st.summary.isNotEmpty) ? st.summary : v.body,
                            style: TextStyle(color: Pal.sub, fontSize: 13.5, height: 1.4)),
                        if (st != null && st.reasons.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                                st.reasons.length == 1
                                    ? 'The full reason is below.'
                                    : 'All ${st.reasons.length} reasons are listed in full below.',
                                style: TextStyle(color: v.color, fontSize: 12.5, fontWeight: FontWeight.w700)),
                          ),
                      ],
                    ),
                  ),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 20),
          _appear(2, SecurityPipeline(state: state, failedHint: rep?.failedStepHint)),
          if (st != null && state != SecState.notStarted)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: FilledButton.tonalIcon(
                onPressed: _openFullReport,
                icon: const Icon(Icons.description_outlined),
                label: const Text('Open the full report'),
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              ),
            ),
          if (status.hasError && st == null)
            Padding(
              padding: const EdgeInsets.only(top: 18),
              child: Text('${status.error}', style: TextStyle(color: Pal.sub)),
            ),
          if (st != null && st.reasons.isNotEmpty) ...[
            _section(st.reasons.length == 1 ? 'Why' : 'Why (${st.reasons.length} reasons)'),
            _appear(
              3,
              Column(children: [
                for (var i = 0; i < st.reasons.length; i++) _reasonCard(i + 1, st.reasons[i], v.color),
              ]),
            ),
          ],
          if (rep != null && rep.failedChecks.isNotEmpty) ...[
            _section('What was found (${rep.failedChecks.length})'),
            for (final c in ([...rep.failedChecks]..sort((x, y) => secCheckSev(x.severity).rank.compareTo(secCheckSev(y.severity).rank))))
              _appear(4, _checkRow(c)),
          ],
          if (report.isLoading && rep == null) ...[
            _section('Report'),
            for (var i = 0; i < 3; i++)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                height: 18,
                width: i == 2 ? 160 : double.infinity,
                decoration: BoxDecoration(color: Pal.field, borderRadius: BorderRadius.circular(9)),
              ),
          ],
          if (rep != null) ..._reportBlocks(rep),
          if (st?.releaseUrl.isNotEmpty ?? false) ...[
            _section('Release'),
            _appear(
              7,
              _tile(Icons.download_rounded, 'Download link', st!.releaseTag.isEmpty ? 'GitHub release' : st.releaseTag,
                  onTap: () => launchUrl(Uri.parse(st.releaseUrl), mode: LaunchMode.externalApplication)),
            ),
          ],
          if (state.canRescan) ...[
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: _rescanning ? null : _rescan,
              icon: _rescanning
                  ? const SizedBox(
                      width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.replay_rounded),
              label: Text(_rescanning ? 'Starting…' : 'Scan again'),
              style: FilledButton.styleFrom(
                  backgroundColor: Pal.accentFill, minimumSize: const Size.fromHeight(50)),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('You can scan again a few times, at most once every 10 minutes.',
                  textAlign: TextAlign.center, style: TextStyle(color: Pal.mute, fontSize: 12)),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _reportBlocks(SecurityReport r) {
    final out = <Widget>[];
    // facts
    out.add(_section('App'));
    out.add(_appear(
      5,
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (r.packageName.isNotEmpty) _fact('Package', r.packageName),
        if (r.versionName.isNotEmpty)
          _fact('Version', '${r.versionName}${r.versionCode > 0 ? ' (${r.versionCode})' : ''}'),
        if (r.permissionRisk.isNotEmpty) _riskFact(r.permissionRisk),
        if (r.completedAt != null) _fact('Checked', _ago(r.completedAt)),
      ]),
    ));
    if (r.apkSha256.isNotEmpty) {
      out.add(Padding(padding: const EdgeInsets.only(top: 8), child: _hashCard(r.apkSha256)));
    }
    // signature
    if (r.signatureSchemes.isNotEmpty || r.signatureVerified != null) {
      out.add(_section('Signature'));
      out.add(_appear(
        6,
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          for (final e in r.signatureSchemes.entries)
            _chip('${e.key.toUpperCase()} ${e.value == true ? 'signed' : '–'}',
                e.value == true ? _green : Pal.mute,
                e.value == true ? Icons.check_rounded : Icons.remove_rounded),
          if (r.signatureVerified != null)
            _chip(r.signatureVerified! ? 'Verified' : 'Not verified',
                r.signatureVerified! ? _green : _red,
                r.signatureVerified! ? Icons.verified_rounded : Icons.gpp_bad_rounded),
        ]),
      ));
    }
    // malware scan
    if (r.vtTotal > 0 || r.vtStatus.isNotEmpty) {
      out.add(_section('Malware scan'));
      out.add(_appear(6, _vt(r)));
    }
    return out;
  }

  Widget _vt(SecurityReport r) {
    final flagged = r.vtMalicious + r.vtSuspicious;
    final color = flagged == 0 ? _green : (flagged < 5 ? _amber : _red);
    if (r.vtTotal == 0) {
      return _tile(Icons.shield_moon_rounded, 'VirusTotal', r.vtStatus.isEmpty ? 'Waiting for the result' : r.vtStatus);
    }
    final frac = (flagged / r.vtTotal).clamp(0.0, 1.0);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Pal.field.withOpacity(.6), borderRadius: BorderRadius.circular(18)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(flagged == 0 ? Icons.verified_user_rounded : Icons.warning_amber_rounded, color: color, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
                flagged == 0
                    ? 'No engine flagged this file'
                    : '$flagged of ${r.vtTotal} engines flagged this file',
                style: TextStyle(color: Pal.ink, fontWeight: FontWeight.w700, fontSize: 14.5)),
          ),
        ]),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: flagged == 0 ? 1 : math.max(.04, frac)),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (context, v, _) => LinearProgressIndicator(
              value: v,
              minHeight: 8,
              color: color,
              backgroundColor: Pal.line.withOpacity(.5),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text('${r.vtTotal} engines checked',
            style: TextStyle(color: Pal.sub, fontSize: 12.5)),
        if (r.vtUrl.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => launchUrl(Uri.parse(r.vtUrl), mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.open_in_new_rounded, size: 16),
              label: const Text('Open the VirusTotal report'),
            ),
          ),
      ]),
    );
  }

  Widget _reasonCard(int n, String text, Color color) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Pal.field.withOpacity(.6), borderRadius: BorderRadius.circular(16)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: color.withOpacity(.16), shape: BoxShape.circle),
            child: Text('$n', style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: SelectableText(text, style: TextStyle(color: Pal.ink, fontSize: 13.5, height: 1.45)),
          ),
        ]),
      );

  Widget _hashCard(String sha) => Tappable(
        radius: BorderRadius.circular(14),
        label: 'Copy SHA-256',
        onTap: () {
          Clipboard.setData(ClipboardData(text: sha));
          _toast('SHA-256 copied');
        },
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(color: Pal.field.withOpacity(.6), borderRadius: BorderRadius.circular(14)),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('SHA-256 · tap to copy', style: TextStyle(color: Pal.mute, fontSize: 11)),
                const SizedBox(height: 3),
                Text(sha,
                    style: TextStyle(
                        color: Pal.ink, fontSize: 11.5, height: 1.35, fontFamily: 'monospace', fontWeight: FontWeight.w600)),
              ]),
            ),
            const SizedBox(width: 8),
            Icon(Icons.copy_rounded, size: 18, color: Pal.sub),
          ]),
        ),
      );

  Widget _checkRow(SecCheck c) {
    final sv = secCheckSev(c.severity);
    final advice = secCheckAdvice(c.code);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: sv.color.withOpacity(.09),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: sv.color.withOpacity(.25)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(secCheckIcon(c.code), color: sv.color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(secCheckTitle(c.code),
                style: TextStyle(color: Pal.ink, fontWeight: FontWeight.w800, fontSize: 14)),
          ),
          const SizedBox(width: 8),
          _chip(sv.label, sv.color, sv.icon),
        ]),
        if (c.message.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: SelectableText(c.message,
                style: TextStyle(color: Pal.ink.withOpacity(.85), fontSize: 13, height: 1.45)),
          ),
        if (advice.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: Pal.surface, borderRadius: BorderRadius.circular(12)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.lightbulb_outline_rounded, size: 17, color: sv.color),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: 'What you can do: ', style: TextStyle(color: Pal.ink, fontWeight: FontWeight.w800)),
                  TextSpan(text: advice, style: TextStyle(color: Pal.sub)),
                ]), style: const TextStyle(fontSize: 12.5, height: 1.4)),
              ),
            ]),
          ),
      ]),
    );
  }

  Widget _fact(String label, String value, {VoidCallback? onTap}) {
    return Tappable(
      radius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(color: Pal.field.withOpacity(.6), borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(label, style: TextStyle(color: Pal.mute, fontSize: 11)),
          Text(value,
              style: TextStyle(color: Pal.ink, fontSize: 13, fontWeight: FontWeight.w700)),
        ]),
      ),
    );
  }

  Widget _riskFact(String risk) {
    final low = risk.toLowerCase();
    final c = low == 'low' ? _green : (low == 'medium' || low == 'moderate' ? _amber : _red);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: c.withOpacity(.12), borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text('Permission risk', style: TextStyle(color: Pal.mute, fontSize: 11)),
        Text(risk[0].toUpperCase() + risk.substring(1),
            style: TextStyle(color: c, fontSize: 13, fontWeight: FontWeight.w800)),
      ]),
    );
  }

  Widget _chip(String t, Color c, IconData i) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: c.withOpacity(.12), borderRadius: BorderRadius.circular(12)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(i, size: 14, color: c),
          const SizedBox(width: 5),
          Text(t, style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w700)),
        ]),
      );

  Widget _tile(IconData i, String t, String sub, {VoidCallback? onTap}) {
    return SpringTap(
      radius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Pal.field.withOpacity(.6), borderRadius: BorderRadius.circular(18)),
        child: Row(children: [
          Icon(i, color: Pal.accent),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t, style: TextStyle(color: Pal.ink, fontWeight: FontWeight.w700)),
              Text(sub, style: TextStyle(color: Pal.sub, fontSize: 12.5)),
            ]),
          ),
          if (onTap != null) Icon(Icons.open_in_new_rounded, size: 18, color: Pal.sub),
        ]),
      ),
    );
  }
}
