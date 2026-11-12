import 'package:flutter/material.dart';
import 'popup_frame.dart';
import 'app_dialog.dart';
import 'package:flutter/services.dart';
import '../core/services/terms_service.dart';
import '../theme/palette.dart';

/// One numbered part of the agreement.
class _Section {
  final String? heading;
  final List<String> clauses;
  _Section(this.heading, this.clauses);
}

bool _looksLikeHeading(String t) {
  if (t.isEmpty || t.length > 56) return false;
  if (t.endsWith(':')) return true;
  return !RegExp(r'[.,;!?]$').hasMatch(t);
}

List<_Section> _parse(String raw) {
  final lines = raw
      .replaceAll('\r', '')
      .split('\n')
      .map((l) => l.trim())
      .toList();
  // A single long paragraph → split into sentences so it reads as clauses.
  final nonEmpty = lines.where((l) => l.isNotEmpty).toList();
  if (nonEmpty.length == 1 && nonEmpty.first.length > 160) {
    final parts = nonEmpty.first
        .split(RegExp(r'(?<=[.!?])\s+'))
        .where((s) => s.trim().isNotEmpty)
        .toList();
    return [_Section(null, parts)];
  }

  final out = <_Section>[];
  String? heading;
  var clauses = <String>[];
  void flush() {
    if (heading != null || clauses.isNotEmpty) {
      out.add(_Section(heading, clauses));
    }
    heading = null;
    clauses = <String>[];
  }

  for (final t in lines) {
    if (t.isEmpty) {
      if (clauses.isNotEmpty) flush();
      continue;
    }
    // Strip leading "1." / "1)" / bullets – numbering is added by the UI.
    final clean = t.replaceFirst(RegExp(r'^(\d+[.)]|[-•*])\s+'), '');
    if (_looksLikeHeading(t)) {
      if (clauses.isNotEmpty) flush();
      if (heading != null) flush();
      heading = clean.endsWith(':') ? clean.substring(0, clean.length - 1) : clean;
    } else {
      clauses.add(clean);
    }
  }
  flush();

  if (out.every((s) => s.heading == null)) {
    return [_Section(null, [for (final s in out) ...s.clauses])];
  }
  return out;
}

/// Opens the agreement as a full page. Returns true when the user accepted.
///
/// [required] = true  → first launch / text changed: must read to the end,
///                       tick the box, then Accept (or Decline = leave app).
/// [required] = false → read-only copy (Settings › Legal).
Future<bool> showAgreement(
  BuildContext context, {
  required Map<String, String> policy,
  bool required = true,
  DateTime? acceptedOn,
}) async {
  final r = await showPopupPage<bool>(
    context,
    AgreementScreen(policy: policy, required: required, acceptedOn: acceptedOn),
    dismissible: !required,
  );
  return r == true;
}

class AgreementScreen extends StatefulWidget {
  final Map<String, String> policy;
  final bool required;
  final DateTime? acceptedOn;
  const AgreementScreen({
    super.key,
    required this.policy,
    required this.required,
    this.acceptedOn,
  });

  @override
  State<AgreementScreen> createState() => _AgreementScreenState();
}

class _AgreementScreenState extends State<AgreementScreen> {
  final _scroll = ScrollController();
  late final List<_Section> _sections;
  bool _atEnd = false;
  bool _checked = false;
  double _read = 0;

  @override
  void initState() {
    super.initState();
    final body = (widget.policy['content'] ?? '').trim();
    _sections = _parse(body.isEmpty ? 'Please use Dark Store responsibly.' : body);
    _scroll.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onScroll());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final max = _scroll.position.maxScrollExtent;
    final p = max <= 0 ? 1.0 : (_scroll.offset / max).clamp(0.0, 1.0);
    final end = max <= 8 || _scroll.offset >= max - 24;
    if (end != _atEnd || (p - _read).abs() > 0.01) {
      setState(() {
        _atEnd = end;
        _read = p;
      });
    }
  }

  Future<void> _decline() async {
    final leave = await showConfirmDialog(
      context,
      icon: Icons.warning_amber_rounded,
      iconColor: const Color(0xFFF59E0B),
      title: 'Decline the agreement?',
      message: 'You need to accept the Terms & Community Agreement to use '
          'DarkRoot Store. If you decline, the app will close.',
      confirmText: 'Decline & exit',
      cancelText: 'Go back',
      destructive: true,
    );
    if (leave) SystemNavigator.pop();
  }

  String _date(DateTime d) {
    const m = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    return '${m[d.month - 1]} ${d.day}, ${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.policy['title'] ?? 'Terms & Agreement';
    final version = widget.policy['version'] ?? '';
    final updated = widget.policy['updatedAt'] ?? '';
    final canAccept = _atEnd && _checked;

    return PopScope(
      canPop: !widget.required,
      child: Scaffold(
        backgroundColor: Pal.bgBottom,
        body: SafeArea(
          child: Column(
            children: [
              // ---------- header ----------
              Container(
                padding: const EdgeInsets.fromLTRB(20, 14, 8, 14),
                decoration: BoxDecoration(
                  color: Pal.surface,
                  border: Border(bottom: BorderSide(color: Pal.line)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Pal.accent.withOpacity(0.14),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Icon(Icons.gavel_rounded,
                          color: Pal.accent, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title,
                              style: TextStyle(
                                  color: Pal.ink,
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                  height: 1.2)),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              if (version.isNotEmpty) _chip('Version $version'),
                              if (updated.isNotEmpty)
                                _chip('Updated $updated'),
                              _chip('DarkRoot Store'),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (!widget.required)
                      IconButton(tooltip: 'Close', 
                        onPressed: () => Navigator.of(context).pop(false),
                        icon: Icon(Icons.close_rounded, color: Pal.sub),
                      ),
                  ],
                ),
              ),
              LinearProgressIndicator(
                value: _read,
                minHeight: 3,
                backgroundColor: Colors.transparent,
                color: Pal.accent,
              ),
              // ---------- document ----------
              Expanded(
                child: Scrollbar(
                  controller: _scroll,
                  child: SingleChildScrollView(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Please read this agreement carefully. By using '
                          'DarkRoot Store you agree to be bound by these terms.',
                          style: TextStyle(
                              color: Pal.sub, fontSize: 13.5, height: 1.5),
                        ),
                        const SizedBox(height: 18),
                        for (var i = 0; i < _sections.length; i++)
                          _sectionView(i + 1, _sections[i]),
                        const SizedBox(height: 8),
                        Center(
                          child: Text('— End of agreement —',
                              style:
                                  TextStyle(color: Pal.mute, fontSize: 12)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // ---------- footer ----------
              Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                decoration: BoxDecoration(
                  color: Pal.surface,
                  border: Border(top: BorderSide(color: Pal.line)),
                ),
                child: widget.required ? _requiredFooter(canAccept) : _readOnlyFooter(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chip(String t) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: Pal.field,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Pal.line),
        ),
        child: Text(t, style: TextStyle(color: Pal.sub, fontSize: 11)),
      );

  Widget _sectionView(int n, _Section s) {
    final numbered = s.heading != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (s.heading != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text('$n.  ${s.heading}',
                  style: TextStyle(
                      color: Pal.ink,
                      fontSize: 16,
                      fontWeight: FontWeight.w800)),
            ),
          for (var i = 0; i < s.clauses.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: numbered ? 38 : 30,
                    child: Text(
                      numbered ? '$n.${i + 1}' : '${i + 1}.',
                      style: TextStyle(
                          color: Pal.accent,
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                          height: 1.5),
                    ),
                  ),
                  Expanded(
                    child: Text(s.clauses[i],
                        style: TextStyle(
                            color: Pal.ink.withOpacity(0.88),
                            fontSize: 14,
                            height: 1.5)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _requiredFooter(bool canAccept) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!_atEnd)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.keyboard_double_arrow_down_rounded,
                    size: 16, color: Pal.mute),
                const SizedBox(width: 6),
                Text('Scroll to the end to continue',
                    style: TextStyle(color: Pal.mute, fontSize: 12.5)),
              ],
            ),
          ),
        InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: _atEnd ? () => setState(() => _checked = !_checked) : null,
          child: Opacity(
            opacity: _atEnd ? 1 : 0.5,
            child: Row(
              children: [
                Checkbox(
                  value: _checked,
                  onChanged:
                      _atEnd ? (v) => setState(() => _checked = v ?? false) : null,
                ),
                Expanded(
                  child: Text(
                    'I have read and agree to the Terms & Community Agreement.',
                    style: TextStyle(color: Pal.ink, fontSize: 13.5),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _decline,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                child: const Text('Decline'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: FilledButton(
                onPressed:
                    canAccept ? () => Navigator.of(context).pop(true) : null,
                style: FilledButton.styleFrom(
                  backgroundColor: Pal.accent,
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                child: const Text('Accept & continue',
                    style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _readOnlyFooter() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.acceptedOn != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.check_circle_rounded,
                    size: 16, color: Color(0xFF22C55E)),
                const SizedBox(width: 6),
                Text('You accepted this agreement on ${_date(widget.acceptedOn!)}',
                    style: TextStyle(color: Pal.sub, fontSize: 12.5)),
              ],
            ),
          ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(false),
          style: FilledButton.styleFrom(
            backgroundColor: Pal.accent,
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14)),
          ),
          child: const Text('Close',
              style: TextStyle(fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}
