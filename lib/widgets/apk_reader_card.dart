import 'package:flutter/material.dart';

import '../core/services/security_api.dart';
import '../theme/palette.dart';
import 'security_status.dart' show secAmber, secGreen, secRed;

/// Shows what the backend read from the APK link (name, package, version, size, signature and
/// every permission with its risk) and which form fields were filled from it. Pure display: the
/// submit screen owns the state and the calls.
class ApkReaderCard extends StatefulWidget {
  final bool hasLink;
  final bool reading;
  final String? error;

  /// The error is "the scanner cannot be reached", not "this link is wrong": calmer wording, and
  /// it says the developer can still submit.
  final bool offline;
  final ApkInspection? result;
  final List<String> warnings;
  final List<String> filled;
  final VoidCallback onRead;
  final VoidCallback onApplyAll;

  const ApkReaderCard({
    super.key,
    required this.hasLink,
    required this.reading,
    required this.error,
    this.offline = false,
    required this.result,
    required this.warnings,
    required this.filled,
    required this.onRead,
    required this.onApplyAll,
  });

  @override
  State<ApkReaderCard> createState() => _ApkReaderCardState();
}

class _ApkReaderCardState extends State<ApkReaderCard> {
  bool _showAll = false;

  static String _android(int? sdk) {
    const names = {
      21: '5.0', 22: '5.1', 23: '6.0', 24: '7.0', 25: '7.1', 26: '8.0', 27: '8.1', 28: '9',
      29: '10', 30: '11', 31: '12', 32: '12L', 33: '13', 34: '14', 35: '15', 36: '16',
    };
    if (sdk == null) return '';
    final n = names[sdk];
    return n == null ? 'API $sdk' : 'Android $n';
  }

  static Color _riskColor(String r) => r == 'high' ? secRed : (r == 'medium' ? secAmber : secGreen);

  Widget _chip(String text, Color color, [IconData? icon]) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: color.withOpacity(.12), borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 14, color: color), const SizedBox(width: 5)],
          Text(text, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final r = widget.result;
    return AnimatedSize(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: Pal.accent.withOpacity(.07), borderRadius: BorderRadius.circular(18)),
        child: _content(context, r),
      ),
    );
  }

  Widget _content(BuildContext context, ApkInspection? r) {
    if (widget.reading) {
      return Row(children: [
        SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: Pal.accent)),
        const SizedBox(width: 12),
        Expanded(
          child: Text('Reading the APK from your link… big files can take up to a minute.',
              style: TextStyle(color: Pal.sub, fontSize: 13, height: 1.35)),
        ),
      ]);
    }
    if (widget.error != null) {
      final off = widget.offline;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(off ? Icons.cloud_off_rounded : Icons.info_outline_rounded, size: 18, color: secAmber),
          const SizedBox(width: 8),
          Expanded(
            child: Text(widget.error!, style: TextStyle(color: Pal.ink, fontSize: 13, height: 1.35)),
          ),
        ]),
        const SizedBox(height: 4),
        Text(
            off
                ? 'You can still fill the fields by hand and submit. The security check starts by itself when the scanner is back.'
                : 'You can still fill the fields by hand.',
            style: TextStyle(color: Pal.sub, fontSize: 12.5, height: 1.35)),
        const SizedBox(height: 6),
        TextButton.icon(
            onPressed: widget.onRead, icon: const Icon(Icons.refresh_rounded, size: 18), label: const Text('Try again')),
      ]);
    }
    if (r == null) {
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.auto_awesome_rounded, size: 20, color: Pal.accent),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Paste the APK link first',
                style: TextStyle(color: Pal.ink, fontWeight: FontWeight.w800, fontSize: 14)),
            const SizedBox(height: 3),
            Text(
                'We read the app name, package, version, size, signature and permissions from the file, so you do not have to type them.',
                style: TextStyle(color: Pal.sub, fontSize: 12.5, height: 1.35)),
            if (widget.hasLink)
              TextButton.icon(
                  onPressed: widget.onRead,
                  icon: const Icon(Icons.search_rounded, size: 18),
                  label: const Text('Read this APK')),
          ]),
        ),
      ]);
    }
    final shown = _showAll ? r.findings : r.findings.where((f) => f.risk != 'low').toList();
    final sorted = [...shown]..sort((a, b) => _rank(a.risk).compareTo(_rank(b.risk)));
    final low = r.findings.length - r.findings.where((f) => f.risk != 'low').length;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Icon(Icons.check_circle_rounded, size: 20, color: secGreen),
        const SizedBox(width: 8),
        Expanded(
          child: Text(r.appLabel.isEmpty ? r.packageName : r.appLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Pal.ink, fontWeight: FontWeight.w800, fontSize: 15)),
        ),
        IconButton(
          tooltip: 'Read again',
          visualDensity: VisualDensity.compact,
          onPressed: widget.onRead,
          icon: Icon(Icons.refresh_rounded, color: Pal.sub, size: 20),
        ),
      ]),
      Text('${r.packageName} · v${r.versionName.isEmpty ? '?' : r.versionName} (${r.versionCode})',
          style: TextStyle(color: Pal.sub, fontSize: 12.5)),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (r.sizeLabel.isNotEmpty) _chip(r.sizeLabel, Pal.accent, Icons.sd_storage_rounded),
        if (r.minSdk != null) _chip('Needs ${_android(r.minSdk)}+', Pal.accent, Icons.android_rounded),
        if (r.signatureVerified != null)
          _chip(r.signatureVerified! ? 'Signature valid' : 'Signature not valid',
              r.signatureVerified! ? secGreen : secRed,
              r.signatureVerified! ? Icons.verified_rounded : Icons.gpp_bad_rounded),
        if (r.permissionRisk.isNotEmpty)
          _chip('Permissions: ${r.permissionRisk}', _riskColor(r.permissionRisk), Icons.privacy_tip_outlined),
        if (r.debuggable) _chip('Debug build', secRed, Icons.bug_report_outlined),
      ]),
      if (widget.filled.isNotEmpty) ...[
        const SizedBox(height: 10),
        Text('Filled from the APK: ${widget.filled.join(', ')}',
            style: TextStyle(color: Pal.sub, fontSize: 12.5, height: 1.35)),
      ],
      for (final w in widget.warnings)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.warning_amber_rounded, size: 17, color: secAmber),
            const SizedBox(width: 7),
            Expanded(child: Text(w, style: TextStyle(color: Pal.ink, fontSize: 12.5, height: 1.35))),
          ]),
        ),
      const SizedBox(height: 6),
      TextButton.icon(
        onPressed: widget.onApplyAll,
        icon: const Icon(Icons.edit_note_rounded, size: 18),
        label: const Text('Use all values from the APK'),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 6),
        child: Text(
            r.permissions.isEmpty
                ? 'This app asks for no permissions.'
                : 'Permissions (${r.permissions.length})',
            style: TextStyle(color: Pal.accentText, fontWeight: FontWeight.w800, fontSize: 13)),
      ),
      if (r.permissionSummary.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(r.permissionSummary, style: TextStyle(color: Pal.sub, fontSize: 12.5, height: 1.35)),
        ),
      for (final c in r.combinations)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text('• $c', style: TextStyle(color: Pal.ink, fontSize: 12.5, height: 1.35)),
        ),
      for (final f in sorted)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
                width: 9,
                height: 9,
                margin: const EdgeInsets.only(top: 5),
                decoration: BoxDecoration(color: _riskColor(f.risk), shape: BoxShape.circle)),
            const SizedBox(width: 9),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(f.shortName,
                    style: TextStyle(color: Pal.ink, fontWeight: FontWeight.w700, fontSize: 12.5)),
                if (f.explanation.isNotEmpty)
                  Text(f.explanation, style: TextStyle(color: Pal.sub, fontSize: 12, height: 1.3)),
              ]),
            ),
          ]),
        ),
      if (low > 0 || _showAll)
        TextButton(
          onPressed: () => setState(() => _showAll = !_showAll),
          child: Text(_showAll ? 'Hide ordinary permissions' : 'Show $low ordinary permissions'),
        ),
      if (r.permissions.isNotEmpty && r.findings.isEmpty)
        Text(r.permissions.map((p) => p.split('.').last).join(', '),
            style: TextStyle(color: Pal.sub, fontSize: 12, height: 1.35)),
    ]);
  }

  static int _rank(String r) => r == 'high' ? 0 : (r == 'medium' ? 1 : 2);
}
