import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/services/security_api.dart';
import '../../../../core/state/security_providers.dart';
import '../../../../core/utils/providers.dart';
import '../../../../theme/palette.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../widgets/security_status.dart';
import '../../../../widgets/store_scaffold.dart';
import '../../../../widgets/tappable.dart';
import '../../../../core/errors/app_error.dart';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String _fmt(DateTime? d) {
  if (d == null) return '–';
  final h = d.hour.toString().padLeft(2, '0');
  final m = d.minute.toString().padLeft(2, '0');
  return '${d.day} ${_months[d.month - 1]} ${d.year}, $h:$m';
}

String _fmtDate(DateTime? d) => d == null ? '–' : '${d.day} ${_months[d.month - 1]} ${d.year}';

String _bytes(int? n) {
  if (n == null || n <= 0) return '–';
  if (n < 1024 * 1024) return '${(n / 1024).toStringAsFixed(0)} KB';
  return '${(n / (1024 * 1024)).toStringAsFixed(1)} MB';
}

String _cap(String t) => t.isEmpty ? t : t[0].toUpperCase() + t.substring(1);

Color _riskColor(String risk) {
  final r = risk.toLowerCase();
  if (r == 'low' || r == 'none' || r == 'safe') return secGreen;
  if (r == 'medium' || r == 'moderate') return secAmber;
  return secRed;
}

/// The whole security report of one submission, readable in the app: every check
/// (passed ones too), app facts, permissions, signing certificate, malware scan and
/// the timeline. Nothing has to be copied out to be read.
class SecurityReportScreen extends ConsumerWidget {
  final String submissionId;
  const SecurityReportScreen({super.key, required this.submissionId});

  void _back(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/apps');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(securityStatusProvider(submissionId));
    final report = ref.watch(securityReportProvider(submissionId));
    final subs = ref.watch(mySubmissionsProvider).valueOrNull ?? const [];
    final sub = subs.where((s) => s.id == submissionId).firstOrNull;
    final st = status.valueOrNull;
    final rep = report.valueOrNull;
    final v = secVisual(st?.state ?? SecState.unknown);
    final name = sub?.name ?? rep?.details?.app?.label ?? 'Security report';
    final pkg = sub?.packageName ?? rep?.packageName ?? '';
    final ver = sub?.version ?? rep?.versionName ?? '';
    final problems = rep?.details?.checks.where((c) => !c.passed).length ?? rep?.failedChecks.length ?? 0;

    Future<void> refresh() async {
      ref.invalidate(securityStatusProvider(submissionId));
      ref.invalidate(securityReportProvider(submissionId));
      try {
        await ref.read(securityReportProvider(submissionId).future);
      } catch (_) {}
    }

    return DefaultTabController(
      length: 6,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: StoreBackground(
          child: SafeArea(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 16, 0),
                child: Row(children: [
                  IconButton(
                    tooltip: 'Back',
                    onPressed: () => _back(context),
                    icon: Icon(Icons.arrow_back_rounded, color: Pal.ink),
                  ),
                  AppIcon(url: sub?.logo ?? '', size: 42, radius: 11, name: name),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: Pal.ink, fontSize: 17, fontWeight: FontWeight.w800)),
                      Text([if (pkg.isNotEmpty) pkg, if (ver.isNotEmpty) 'v$ver'].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: Pal.sub, fontSize: 12.5)),
                    ]),
                  ),
                  const SizedBox(width: 8),
                  Tooltip(message: v.title, child: Icon(v.icon, color: v.color, size: 26)),
                ]),
              ),
              const SizedBox(height: 8),
              TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                labelColor: Pal.accent,
                unselectedLabelColor: Pal.sub,
                indicatorColor: Pal.accent,
                dividerColor: Pal.line,
                labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                tabs: [
                  const Tab(text: 'Overview'),
                  Tab(text: problems > 0 ? 'Checks ($problems)' : 'Checks'),
                  const Tab(text: 'App'),
                  const Tab(text: 'Permissions'),
                  const Tab(text: 'Signature'),
                  const Tab(text: 'Scan & timeline'),
                ],
              ),
              Expanded(
                child: _body(context, ref, status, report, st, rep, refresh),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _body(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<SecurityStatus> status,
    AsyncValue<SecurityReport> report,
    SecurityStatus? st,
    SecurityReport? rep,
    Future<void> Function() refresh,
  ) {
    if (rep == null && report.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (rep == null) {
      final err = report.error ?? status.error;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.cloud_off_rounded, size: 44, color: Pal.mute),
            const SizedBox(height: 12),
            Text(err == null ? 'The report is not available yet.' : friendly(err),
                textAlign: TextAlign.center, style: TextStyle(color: Pal.sub, height: 1.4)),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: refresh,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ]),
        ),
      );
    }
    final d = rep.details;
    Widget page(List<Widget> children) => RefreshIndicator(
          onRefresh: refresh,
          child: ListView(
            // Clamping: no stretch/bounce past the end (that showed as an endless blank area).
            physics: const AlwaysScrollableScrollPhysics(parent: ClampingScrollPhysics()),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
            children: children,
          ),
        );
    return TabBarView(children: [
      page(_overview(context, st, rep)),
      page(_checks(rep)),
      page(_app(rep, d?.app)),
      page(_permissions(rep, d?.permissions)),
      page(_signature(context, rep, d)),
      page(_scanAndTimeline(context, rep, d)),
    ]);
  }

  // ───────────── Overview ─────────────

  List<Widget> _overview(BuildContext context, SecurityStatus? st, SecurityReport r) {
    final v = secVisual(st?.state ?? SecState.unknown);
    final checks = r.details?.checks ?? const <DetailCheck>[];
    int count(bool Function(DetailCheck) f) => checks.where(f).length;
    final passed = count((c) => c.passed);
    final blocking = count((c) => !c.passed && secCheckSev(c.severity).rank == 0);
    final review = count((c) => !c.passed && secCheckSev(c.severity).rank == 1);
    final notes = count((c) => !c.passed && secCheckSev(c.severity).rank == 2);
    final reasons = st?.reasons ?? const <String>[];
    return [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [v.color.withOpacity(.20), v.color.withOpacity(.06)],
          ),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(v.icon, color: v.color, size: 30),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(v.title, style: TextStyle(color: Pal.ink, fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(v.body, style: TextStyle(color: Pal.sub, fontSize: 13.5, height: 1.4)),
            ]),
          ),
        ]),
      ),
      if (checks.isNotEmpty) ...[
        const SizedBox(height: 14),
        Row(children: [
          _Stat('$passed', 'Passed', secGreen),
          const SizedBox(width: 8),
          _Stat('$notes', 'Notes', Pal.accent),
          const SizedBox(width: 8),
          _Stat('$review', 'Review', secAmber),
          const SizedBox(width: 8),
          _Stat('$blocking', 'Blocking', secRed),
        ]),
      ],
      if (reasons.isNotEmpty) ...[
        const _Heading('Why'),
        for (var i = 0; i < reasons.length; i++)
          _Card(
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _Dot('${i + 1}', v.color),
              const SizedBox(width: 10),
              Expanded(
                child: SelectableText(reasons[i],
                    style: TextStyle(color: Pal.ink, fontSize: 13.5, height: 1.45)),
              ),
            ]),
          ),
      ],
      const _Heading('This build'),
      _Card(
        child: Column(children: [
          _Row('Package', r.packageName.isEmpty ? '–' : r.packageName),
          _Row('Version', r.versionName.isEmpty ? '–' : '${r.versionName}${r.versionCode > 0 ? ' (${r.versionCode})' : ''}'),
          _Row('Last checked', _fmt(r.completedAt ?? st?.updatedAt)),
          if (r.permissionRisk.isNotEmpty)
            _Row('Permission risk', _cap(r.permissionRisk), valueColor: _riskColor(r.permissionRisk)),
          if (r.apkSha256.isNotEmpty) _Row('APK SHA-256', r.apkSha256, mono: true, copyable: true),
        ]),
      ),
      if (st?.releaseUrl.isNotEmpty ?? false) ...[
        const _Heading('Release'),
        _LinkTile(Icons.download_rounded, 'Download link', st!.releaseTag.isEmpty ? 'GitHub release' : st.releaseTag,
            st.releaseUrl),
      ],
      if (r.details == null) ...[
        const SizedBox(height: 16),
        _Note('The security server did not send the detailed read-out for this build. Pull down to refresh, '
            'or check that the backend is up to date.'),
      ],
    ];
  }

  // ───────────── Checks ─────────────

  List<Widget> _checks(SecurityReport r) {
    final all = r.details?.checks;
    if (all == null) {
      // older backend: only the findings are known
      if (r.failedChecks.isEmpty) return [const _Empty(Icons.fact_check_outlined, 'No findings for this build.')];
      return [
        const _Heading('What was found'),
        for (final c in r.failedChecks) _CheckCard(c.code, c.message, c.severity, passed: false),
      ];
    }
    final bad = all.where((c) => !c.passed).toList()
      ..sort((a, b) => secCheckSev(a.severity).rank.compareTo(secCheckSev(b.severity).rank));
    final ok = all.where((c) => c.passed).toList();
    if (all.isEmpty) return [const _Empty(Icons.fact_check_outlined, 'No checks were recorded yet.')];
    return [
      if (bad.isNotEmpty) ...[
        _Heading('Needs your attention (${bad.length})', first: true),
        for (final c in bad) _CheckCard(c.code, c.message, c.severity, passed: false),
      ] else
        _Note('Every check passed. Nothing needs your attention.', color: secGreen, icon: Icons.verified_rounded),
      if (ok.isNotEmpty) ...[
        _Heading('Passed (${ok.length})'),
        for (final c in ok) _CheckCard(c.code, c.message, c.severity, passed: true),
      ],
    ];
  }

  // ───────────── App ─────────────

  List<Widget> _app(SecurityReport r, AppFacts? a) {
    if (a == null) return [const _Empty(Icons.android_rounded, 'App details appear after the APK has been analysed.')];
    String yn(bool? b) => b == null ? '–' : (b ? 'Yes' : 'No');
    return [
      _Card(
        child: Column(children: [
          if (a.label.isNotEmpty) _Row('App name in the APK', a.label),
          _Row('Package', r.packageName.isEmpty ? '–' : r.packageName),
          _Row('Version', r.versionName.isEmpty ? '–' : '${r.versionName} (${r.versionCode})'),
          _Row('APK size', _bytes(a.apkSize)),
          _Row('Android versions', '${a.minSdk != null ? 'API ${a.minSdk}' : '?'} → ${a.targetSdk != null ? 'API ${a.targetSdk}' : '?'}'),
          if (a.dexFiles != null) _Row('Code files (dex)', '${a.dexFiles}'),
          if (a.nativeAbis.isNotEmpty) _Row('Native code', a.nativeAbis.join(', ')),
        ]),
      ),
      const _Heading('Build flags'),
      _Card(
        child: Column(children: [
          _Row('Debuggable', yn(a.debuggable), valueColor: a.debuggable == true ? secAmber : null),
          _Row('Test-only', yn(a.testOnly), valueColor: a.testOnly == true ? secAmber : null),
          _Row('Allows backup', yn(a.allowBackup)),
          _Row('Allows plain HTTP', yn(a.cleartextTraffic), valueColor: a.cleartextTraffic == true ? secAmber : null),
        ]),
      ),
      const _Heading('Components'),
      _Card(
        child: Column(children: [
          for (final e in a.components.entries)
            _Row(e.key, '${e.value.total}${e.value.exported > 0 ? '  ·  ${e.value.exported} exported' : ''}'),
        ]),
      ),
    ];
  }

  // ───────────── Permissions ─────────────

  List<Widget> _permissions(SecurityReport r, PermissionFacts? p) {
    if (p == null) return [const _Empty(Icons.privacy_tip_outlined, 'Permissions appear after the APK has been analysed.')];
    final risk = p.riskLevel.isEmpty ? r.permissionRisk : p.riskLevel;
    return [
      if (risk.isNotEmpty)
        _Card(
          tint: _riskColor(risk),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.privacy_tip_rounded, color: _riskColor(risk)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${_cap(risk)} risk${p.riskScore != null ? '  ·  score ${p.riskScore}' : ''}',
                    style: TextStyle(color: Pal.ink, fontWeight: FontWeight.w800, fontSize: 15)),
                if (p.summary.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(p.summary, style: TextStyle(color: Pal.sub, fontSize: 13, height: 1.4)),
                  ),
              ]),
            ),
          ]),
        ),
      if (p.combinations.isNotEmpty) ...[
        const _Heading('Risky combinations'),
        for (final c in p.combinations)
          _Note(c, color: secAmber, icon: Icons.warning_amber_rounded),
      ],
      if (p.findings.isNotEmpty) ...[
        _Heading('Sensitive permissions (${p.findings.length})'),
        for (final f in p.findings)
          _Card(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: SelectableText(f.permission.split('.').last,
                      style: TextStyle(color: Pal.ink, fontWeight: FontWeight.w800, fontSize: 13.5)),
                ),
                const SizedBox(width: 8),
                if (f.risk.isNotEmpty) _Pill(_cap(f.risk), _riskColor(f.risk), Icons.circle, small: true),
              ]),
              if (f.category.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(_cap(f.category), style: TextStyle(color: Pal.mute, fontSize: 11.5)),
                ),
              if (f.explanation.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(f.explanation, style: TextStyle(color: Pal.sub, fontSize: 12.5, height: 1.4)),
                ),
            ]),
          ),
      ],
      _Heading('All permissions (${p.all.length})'),
      if (p.all.isEmpty)
        _Note('The app asks for no permissions.', color: secGreen, icon: Icons.verified_rounded)
      else
        _Card(
          child: SelectableText(p.all.join('\n'),
              style: TextStyle(color: Pal.ink, fontSize: 12, height: 1.6, fontFamily: 'monospace')),
        ),
      if (p.custom.isNotEmpty) ...[
        _Heading('Permissions the app defines (${p.custom.length})'),
        _Card(
          child: SelectableText(p.custom.join('\n'),
              style: TextStyle(color: Pal.ink, fontSize: 12, height: 1.6, fontFamily: 'monospace')),
        ),
      ],
    ];
  }

  // ───────────── Signature ─────────────

  List<Widget> _signature(BuildContext context, SecurityReport r, SecurityDetails? d) {
    final ok = r.signatureVerified;
    final signers = d?.signers ?? const <SignerFacts>[];
    if (ok == null && signers.isEmpty && r.signatureSchemes.isEmpty) {
      return [const _Empty(Icons.key_rounded, 'Signature details appear after the APK has been analysed.')];
    }
    final c = ok == true ? secGreen : (ok == false ? secRed : Pal.mute);
    final now = DateTime.now();
    return [
      _Card(
        tint: c,
        child: Row(children: [
          Icon(ok == true ? Icons.verified_rounded : Icons.gpp_bad_rounded, color: c),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
                ok == true ? 'The signature is valid' : (ok == false ? 'The signature could not be verified' : 'Signature status unknown'),
                style: TextStyle(color: Pal.ink, fontWeight: FontWeight.w800, fontSize: 15)),
          ),
        ]),
      ),
      if (r.signatureSchemes.isNotEmpty) ...[
        const _Heading('Signing schemes'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final e in r.signatureSchemes.entries)
            _Pill('${e.key.toUpperCase()} ${e.value == true ? 'signed' : 'not used'}',
                e.value == true ? secGreen : Pal.mute,
                e.value == true ? Icons.check_circle_rounded : Icons.remove_circle_outline_rounded),
        ]),
      ],
      for (final e in d?.signatureErrors ?? const <String>[]) _Note(e, color: secRed, icon: Icons.error_outline_rounded),
      for (final w in d?.signatureWarnings ?? const <String>[]) _Note(w, color: secAmber, icon: Icons.warning_amber_rounded),
      for (var i = 0; i < signers.length; i++) ...[
        _Heading(signers.length == 1 ? 'Signing certificate' : 'Signing certificate ${i + 1}'),
        _Card(
          child: Column(children: [
            if (signers[i].subject.isNotEmpty) _Row('Owner', signers[i].subject),
            if (signers[i].issuer.isNotEmpty) _Row('Issuer', signers[i].issuer),
            _Row('Valid from', _fmtDate(signers[i].notBefore)),
            _Row('Valid until', _fmtDate(signers[i].notAfter),
                valueColor: (signers[i].notAfter != null && signers[i].notAfter!.isBefore(now)) ? secAmber : null),
            if (signers[i].keyAlgorithm.isNotEmpty)
              _Row('Key', '${signers[i].keyAlgorithm}${signers[i].keyBits != null ? ' ${signers[i].keyBits}-bit' : ''}'),
            if (signers[i].signatureAlgorithm.isNotEmpty) _Row('Algorithm', signers[i].signatureAlgorithm),
            if (signers[i].sha256.isNotEmpty) _Row('Fingerprint (SHA-256)', signers[i].sha256, mono: true, copyable: true),
          ]),
        ),
      ],
    ];
  }

  // ───────────── Malware scan + timeline ─────────────

  List<Widget> _scanAndTimeline(BuildContext context, SecurityReport r, SecurityDetails? d) {
    final s = d?.scan;
    final tl = d?.timeline ?? const <TimelineEntry>[];
    final total = s?.totalEngines ?? r.vtTotal;
    final mal = s?.malicious ?? r.vtMalicious;
    final sus = s?.suspicious ?? r.vtSuspicious;
    final url = (s?.reportUrl.isNotEmpty ?? false) ? s!.reportUrl : r.vtUrl;
    final hasScan = s != null || r.vtStatus.isNotEmpty;
    final clean = mal == 0 && sus == 0;
    return [
      _Heading('Malware scan', first: true),
      if (!hasScan)
        const _Empty(Icons.shield_moon_outlined, 'The malware scan has not finished yet.')
      else ...[
        _Card(
          tint: clean ? secGreen : (mal > 0 ? secRed : secAmber),
          child: Row(children: [
            Icon(clean ? Icons.verified_user_rounded : Icons.shield_moon_rounded,
                color: clean ? secGreen : (mal > 0 ? secRed : secAmber)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                  total == 0
                      ? _cap((s?.status.isNotEmpty ?? false) ? s!.status : r.vtStatus)
                      : (clean ? 'No engine flagged this app ($total engines)' : '$mal malicious · $sus suspicious (of $total engines)'),
                  style: TextStyle(color: Pal.ink, fontWeight: FontWeight.w800, fontSize: 14.5)),
            ),
          ]),
        ),
        if (s != null && total > 0) ...[
          const SizedBox(height: 10),
          Row(children: [
            _Stat('${s.malicious}', 'Malicious', secRed),
            const SizedBox(width: 8),
            _Stat('${s.suspicious}', 'Suspicious', secAmber),
            const SizedBox(width: 8),
            _Stat('${s.harmless}', 'Harmless', secGreen),
            const SizedBox(width: 8),
            _Stat('${s.undetected}', 'Undetected', Pal.mute),
          ]),
        ],
        if (s != null && (s.analysisDate != null || s.threatLabel.isNotEmpty)) ...[
          const SizedBox(height: 10),
          _Card(
            child: Column(children: [
              if (s.analysisDate != null) _Row('Scanned', _fmt(s.analysisDate)),
              if (s.threatLabel.isNotEmpty) _Row('Threat label', s.threatLabel, valueColor: secRed),
              if (s.threatNames.isNotEmpty) _Row('Names', s.threatNames.join(', ')),
            ]),
          ),
        ],
        if (s != null && s.detections.isNotEmpty) ...[
          _Heading('Engines that flagged it (${s.detections.length})'),
          _Card(
            child: Column(children: [
              for (final x in s.detections)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      flex: 4,
                      child: Text(x.engine, style: TextStyle(color: Pal.ink, fontWeight: FontWeight.w700, fontSize: 13)),
                    ),
                    Expanded(
                      flex: 6,
                      child: SelectableText(x.result.isEmpty ? _cap(x.category) : x.result,
                          style: TextStyle(color: x.category.toLowerCase() == 'malicious' ? secRed : secAmber, fontSize: 12.5)),
                    ),
                  ]),
                ),
            ]),
          ),
        ],
        if (url.isNotEmpty) ...[
          const SizedBox(height: 10),
          _LinkTile(Icons.shield_moon_rounded, 'Full VirusTotal report', 'Opens in your browser', url),
        ],
      ],
      const _Heading('Timeline'),
      if (tl.isEmpty)
        const _Empty(Icons.timeline_rounded, 'No steps were recorded yet.')
      else
        _Card(
          child: Column(children: [
            for (var i = 0; i < tl.length; i++)
              IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SizedBox(
                    width: 22,
                    child: Column(children: [
                      Container(
                        margin: const EdgeInsets.only(top: 5),
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                            color: i == tl.length - 1 ? Pal.accent : Pal.mute, shape: BoxShape.circle),
                      ),
                      if (i != tl.length - 1) Expanded(child: Container(width: 2, color: Pal.line)),
                    ]),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(tl[i].label, style: TextStyle(color: Pal.ink, fontWeight: FontWeight.w700, fontSize: 13.5)),
                        Text(_fmt(tl[i].at), style: TextStyle(color: Pal.mute, fontSize: 11.5)),
                      ]),
                    ),
                  ),
                ]),
              ),
          ]),
        ),
    ];
  }
}

// ───────────────────────── small building blocks ─────────────────────────

class _Heading extends StatelessWidget {
  final String text;
  final bool first;
  const _Heading(this.text, {this.first = false});
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(4, first ? 0 : 20, 4, 8),
        child: Semantics(
          header: true,
          child: Text(text, style: TextStyle(color: Pal.accentText, fontSize: 13, fontWeight: FontWeight.w800)),
        ),
      );
}

class _Card extends StatelessWidget {
  final Widget child;
  final Color? tint;
  const _Card({required this.child, this.tint});
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: tint != null ? tint!.withOpacity(.10) : Pal.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: tint != null ? tint!.withOpacity(.28) : Pal.line),
        ),
        child: child,
      );
}

class _Row extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  final bool mono;
  final bool copyable;
  const _Row(this.label, this.value, {this.valueColor, this.mono = false, this.copyable = false});

  @override
  Widget build(BuildContext context) {
    final text = Text(value,
        style: TextStyle(
            color: valueColor ?? Pal.ink,
            fontSize: mono ? 11.5 : 13.5,
            height: 1.35,
            fontFamily: mono ? 'monospace' : null,
            fontWeight: FontWeight.w700));
    final body = Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(color: Pal.mute, fontSize: 11.5)),
        const SizedBox(height: 2),
        if (copyable)
          Row(children: [
            Expanded(child: text),
            const SizedBox(width: 8),
            Icon(Icons.copy_rounded, size: 16, color: Pal.sub),
          ])
        else
          SelectableText.rich(TextSpan(text: value, style: text.style)),
      ]),
    );
    if (!copyable) return body;
    return Tappable(
      radius: BorderRadius.circular(10),
      label: 'Copy $label',
      onTap: () {
        Clipboard.setData(ClipboardData(text: value));
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text('$label copied')));
      },
      child: body,
    );
  }
}

class _Pill extends StatelessWidget {
  final String text;
  final Color color;
  final IconData icon;
  final bool small;
  const _Pill(this.text, this.color, this.icon, {this.small = false});
  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: small ? 8 : 10, vertical: small ? 4 : 6),
        decoration: BoxDecoration(color: color.withOpacity(.12), borderRadius: BorderRadius.circular(12)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: small ? 10 : 14, color: color),
          const SizedBox(width: 5),
          Text(text,
              maxLines: 1,
              style: TextStyle(color: color, fontSize: small ? 11 : 12, fontWeight: FontWeight.w700)),
        ]),
      );
}

class _Stat extends StatelessWidget {
  final String value;
  final String label;
  final Color color;
  const _Stat(this.value, this.label, this.color);
  @override
  Widget build(BuildContext context) => Expanded(
        child: Semantics(
          label: '$value $label',
          excludeSemantics: true,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(color: color.withOpacity(.12), borderRadius: BorderRadius.circular(16)),
            child: Column(children: [
              Text(value, style: TextStyle(color: color, fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Pal.sub, fontSize: 11.5, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      );
}

class _Dot extends StatelessWidget {
  final String text;
  final Color color;
  const _Dot(this.text, this.color);
  @override
  Widget build(BuildContext context) => Container(
        width: 22,
        height: 22,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: color.withOpacity(.16), shape: BoxShape.circle),
        child: Text(text, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w800)),
      );
}

class _Note extends StatelessWidget {
  final String text;
  final Color? color;
  final IconData icon;
  const _Note(this.text, {this.color, this.icon = Icons.info_outline_rounded});
  @override
  Widget build(BuildContext context) {
    final c = color ?? Pal.accent;
    return _Card(
      tint: c,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: c, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: SelectableText(text, style: TextStyle(color: Pal.ink, fontSize: 13, height: 1.45)),
        ),
      ]),
    );
  }
}

class _Empty extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Empty(this.icon, this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 12),
        child: Column(children: [
          Icon(icon, size: 40, color: Pal.mute),
          const SizedBox(height: 10),
          Text(text, textAlign: TextAlign.center, style: TextStyle(color: Pal.sub, height: 1.4)),
        ]),
      );
}

class _LinkTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String sub;
  final String url;
  const _LinkTile(this.icon, this.title, this.sub, this.url);
  @override
  Widget build(BuildContext context) => Tappable(
        radius: BorderRadius.circular(18),
        label: title,
        onTap: () async {
          final u = Uri.tryParse(url);
          if (u != null) await launchUrl(u, mode: LaunchMode.externalApplication);
        },
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
              color: Pal.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: Pal.line)),
          child: Row(children: [
            Icon(icon, color: Pal.accent),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: TextStyle(color: Pal.ink, fontWeight: FontWeight.w700)),
                Text(sub, style: TextStyle(color: Pal.sub, fontSize: 12.5)),
              ]),
            ),
            Icon(Icons.open_in_new_rounded, size: 18, color: Pal.sub),
          ]),
        ),
      );
}

/// One check, passed or not: title, the backend's own sentence, and (for findings) what to do about it.
class _CheckCard extends StatelessWidget {
  final String code;
  final String message;
  final String severity;
  final bool passed;
  const _CheckCard(this.code, this.message, this.severity, {required this.passed});

  @override
  Widget build(BuildContext context) {
    final sv = secCheckSev(severity);
    final color = passed ? secGreen : sv.color;
    final advice = passed ? '' : secCheckAdvice(code);
    return _Card(
      tint: passed ? null : color,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(passed ? Icons.check_circle_rounded : secCheckIcon(code), color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(secCheckTitle(code),
                style: TextStyle(color: Pal.ink, fontWeight: FontWeight.w800, fontSize: 14)),
          ),
          const SizedBox(width: 8),
          _Pill(passed ? 'Passed' : sv.label, color, passed ? Icons.check_rounded : sv.icon, small: true),
        ]),
        if (message.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: SelectableText(message,
                style: TextStyle(color: passed ? Pal.sub : Pal.ink.withOpacity(.88), fontSize: 13, height: 1.45)),
          ),
        if (advice.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: Pal.surface, borderRadius: BorderRadius.circular(12)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.lightbulb_outline_rounded, size: 17, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: 'What you can do: ', style: TextStyle(color: Pal.ink, fontWeight: FontWeight.w800)),
                    TextSpan(text: advice, style: TextStyle(color: Pal.sub)),
                  ]),
                  style: const TextStyle(fontSize: 12.5, height: 1.4),
                ),
              ),
            ]),
          ),
      ]),
    );
  }
}
