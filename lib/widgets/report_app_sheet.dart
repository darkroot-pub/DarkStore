import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/utils/providers.dart';
import '../theme/palette.dart';

class ReportCategory {
  final String id;
  final String label;
  final IconData icon;
  final String hint;
  const ReportCategory(this.id, this.label, this.icon, this.hint);
}

const _kAppCategories = [
  ReportCategory('Malware', 'Malware', Icons.bug_report_rounded,
      'Harmful behaviour, spyware, hidden installs…'),
  ReportCategory('Spam', 'Spam / scam', Icons.mark_email_unread_rounded,
      'Fake app, misleading listing, spam…'),
  ReportCategory('Broken', 'Not working', Icons.build_circle_rounded,
      'Crashes, will not install, wrong file…'),
  ReportCategory('Copyright', 'Copyright', Icons.copyright_rounded,
      'Stolen or cloned app, icon or content…'),
  ReportCategory('Inappropriate', 'Inappropriate', Icons.block_rounded,
      'Offensive or unsafe content…'),
  ReportCategory('Other', 'Other', Icons.more_horiz_rounded,
      'Anything else we should know…'),
];

/// Report an app. Same signature as before.
Future<void> showReportAppSheet(
  BuildContext context,
  WidgetRef ref, {
  required String appId,
  required String appName,
}) {
  return showReportSheet(
    context,
    title: 'Report app',
    subtitle: appName,
    icon: Icons.flag_rounded,
    categories: _kAppCategories,
    submitLabel: 'Send report',
    onSubmit: (cat, text) async {
      final user = ref.read(currentUserProvider);
      if (user == null || user.isAnonymous) {
        throw 'Sign in to report an app.';
      }
      await ref.read(extraDatasourceProvider).reportApp(
            appId: appId,
            appName: appName,
            reporterUid: user.uid,
            reporterEmail: user.email ?? user.uid,
            reason: '$cat – $text',
          );
    },
  );
}

/// Generic, themed report bottom sheet used by every report entry point.
Future<void> showReportSheet(
  BuildContext context, {
  required String title,
  required String subtitle,
  required IconData icon,
  required List<ReportCategory> categories,
  required Future<void> Function(String category, String text) onSubmit,
  String submitLabel = 'Send report',
  int minLength = 10,
  int maxLength = 1000,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _ReportSheet(
      title: title,
      subtitle: subtitle,
      icon: icon,
      categories: categories,
      onSubmit: onSubmit,
      submitLabel: submitLabel,
      minLength: minLength,
      maxLength: maxLength,
    ),
  );
  if (sent == true) {
    messenger.showSnackBar(
      const SnackBar(content: Text('Thanks — your report was sent.')),
    );
  }
}

class _ReportSheet extends StatefulWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final List<ReportCategory> categories;
  final Future<void> Function(String category, String text) onSubmit;
  final String submitLabel;
  final int minLength;
  final int maxLength;
  const _ReportSheet({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.categories,
    required this.onSubmit,
    required this.submitLabel,
    required this.minLength,
    required this.maxLength,
  });

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  final _text = TextEditingController();
  late ReportCategory _cat = widget.categories.first;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final t = _text.text.trim();
    if (t.length < widget.minLength) {
      setState(() => _error =
          'Please describe the problem (at least ${widget.minLength} characters).');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSubmit(_cat.id, t);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = '$e'.replaceFirst('Exception: ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Container(
        decoration: BoxDecoration(
          color: Pal.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Pal.line,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: Colors.redAccent.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child:
                        Icon(widget.icon, color: Colors.redAccent, size: 26),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.title,
                            style: TextStyle(
                                color: Pal.ink,
                                fontSize: 19,
                                fontWeight: FontWeight.w800)),
                        if (widget.subtitle.isNotEmpty)
                          Text(widget.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: Pal.sub, fontSize: 13)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Text('What is the problem?',
                  style: TextStyle(
                      color: Pal.ink,
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in widget.categories)
                    ChoiceChip(
                      avatar: Icon(c.icon,
                          size: 16,
                          color: _cat == c ? Colors.white : Pal.sub),
                      label: Text(c.label),
                      selected: _cat == c,
                      showCheckmark: false,
                      selectedColor: Colors.redAccent,
                      backgroundColor: Pal.field,
                      side: BorderSide(
                          color: _cat == c ? Colors.redAccent : Pal.line),
                      labelStyle: TextStyle(
                        color: _cat == c ? Colors.white : Pal.ink,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                      onSelected: _busy
                          ? null
                          : (_) => setState(() => _cat = c),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _text,
                enabled: !_busy,
                maxLines: 5,
                minLines: 4,
                maxLength: widget.maxLength,
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                decoration: InputDecoration(
                  hintText: _cat.hint,
                  filled: true,
                  fillColor: Pal.field,
                  counterStyle: TextStyle(color: Pal.mute),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(color: Colors.redAccent),
                  ),
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2, bottom: 4),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline,
                          size: 16, color: Colors.redAccent),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(_error!,
                            style: const TextStyle(
                                color: Colors.redAccent, fontSize: 12.5)),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed:
                          _busy ? null : () => Navigator.of(context).pop(false),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: _busy ? null : _send,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFD32F2F), // white text 4.9:1
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                      icon: _busy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.send_rounded, size: 18),
                      label: Text(widget.submitLabel),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Reports are reviewed by the DarkStore team.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Pal.mute, fontSize: 11.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
