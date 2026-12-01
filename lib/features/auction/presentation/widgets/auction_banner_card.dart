import 'package:flutter/material.dart';

import '../../../../core/services/image_upload_service.dart';
import '../../../../core/services/notifier_api.dart';
import '../../../../core/state/perf_settings.dart';
import '../../../../theme/palette.dart';
import '../../../../widgets/smart_image.dart';
import '../../../../widgets/ui_kit.dart';
import '../../data/auction_logic.dart';
import '../../data/auction_models.dart';
import 'auction_parts.dart';

class _StatusMeta {
  final Color tone;
  final IconData icon;
  final String head, pill;
  const _StatusMeta(this.tone, this.icon, this.head, this.pill);
}

_StatusMeta _meta(String status) {
  switch (status) {
    case 'approved':
      return _StatusMeta(Pal.success, Icons.check_circle_rounded, 'Your banner is live', 'Live');
    case 'pending':
      return _StatusMeta(Pal.warning, Icons.hourglass_top_rounded, 'Waiting for approval', 'In review');
    case 'rejected':
      return _StatusMeta(Pal.danger, Icons.edit_note_rounded, 'Your banner needs changes', 'Changes needed');
    default:
      return _StatusMeta(Pal.gold, Icons.emoji_events_rounded, 'You won the Home banner!', 'Picture needed');
  }
}

/// The winner's card: add the banner picture, see a live preview of how it looks on Home, follow the review.
class AuctionBannerCard extends StatefulWidget {
  final MyBanner banner;
  final AuctionConfig config;
  final VoidCallback onChanged;
  const AuctionBannerCard({super.key, required this.banner, required this.config, required this.onChanged});

  @override
  State<AuctionBannerCard> createState() => _AuctionBannerCardState();
}

class _AuctionBannerCardState extends State<AuctionBannerCard> {
  late final TextEditingController _title;
  late final TextEditingController _sub;
  late final TextEditingController _btn;
  late final TextEditingController _link;
  String _image = '';
  bool _uploading = false;
  bool _sending = false;
  bool _editing = false;
  bool _showLink = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    final b = widget.banner;
    _title = TextEditingController(text: b.title);
    _sub = TextEditingController(text: b.subtitle);
    _btn = TextEditingController(text: b.buttonText);
    _link = TextEditingController();
    _image = b.imageUrl;
    for (final c in [_title, _sub, _btn, _link]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _sub.dispose();
    _btn.dispose();
    _link.dispose();
    super.dispose();
  }

  /// The picture that will be sent: a pasted https link wins over an uploaded picture.
  String get _picture {
    final l = _link.text.trim();
    return l.startsWith('https://') ? l : _image;
  }

  Future<void> _pick() async {
    setState(() {
      _uploading = true;
      _error = '';
    });
    try {
      final url = await ImageUploadService.instance.pickAndUpload(folder: 'submissions');
      if (!mounted) return;
      if (url != null && url.isNotEmpty) _image = url;
    } catch (_) {
      if (mounted) _error = 'Upload failed. Check your connection, or use a picture link instead.';
    }
    if (mounted) setState(() => _uploading = false);
  }

  Future<void> _send() async {
    final url = _picture;
    if (!url.startsWith('https://')) {
      setState(() => _error = 'Add a banner picture first (upload one or use an https link).');
      return;
    }
    setState(() {
      _sending = true;
      _error = '';
    });
    final r = await NotifierApi.instance.post('/auction/banner', {
      'imageUrl': url,
      'title': _title.text.trim(),
      'subtitle': _sub.text.trim(),
      'buttonText': _btn.text.trim(),
    });
    if (!mounted) return;
    setState(() => _sending = false);
    if (r['ok'] == true) {
      PerfSettings.tick();
      setState(() => _editing = false);
      widget.onChanged();
    } else {
      setState(() => _error = '${r['message'] ?? 'Could not send the banner.'}');
    }
  }

  Widget _pictureBox(bool canEdit) {
    final url = _picture;
    final preview = _Preview(image: url, title: _title.text, subtitle: _sub.text, button: _btn.text);
    if (!canEdit) return url.isEmpty ? const SizedBox.shrink() : preview;
    final busy = _uploading || _sending;
    return Semantics(
      button: true,
      label: url.isEmpty ? 'Add banner picture' : 'Change banner picture',
      child: ClipRRect(
        borderRadius: Rd.of(Rd.xl),
        child: Stack(children: [
          InkWell(
            onTap: busy ? null : _pick,
            child: url.isEmpty ? _EmptyPicture(hint: widget.config.bannerSize) : preview,
          ),
          if (url.isNotEmpty && !busy)
            Positioned(
              right: Sp.sm + 2,
              top: Sp.sm + 2,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: Sp.md - 2, vertical: Sp.xs + 1),
                  decoration: BoxDecoration(color: Colors.black54, borderRadius: Rd.chip),
                  child: const Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.edit_rounded, size: 14, color: Colors.white),
                    SizedBox(width: Sp.xs),
                    Text('Change', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ),
            ),
          if (_uploading)
            const Positioned.fill(
              child: ColoredBox(color: Colors.black45, child: Center(child: CircularProgressIndicator(color: Colors.white))),
            ),
        ]),
      ),
    );
  }

  Widget _fields() {
    return Column(children: [
      TextField(
        controller: _title,
        maxLength: 40,
        textInputAction: TextInputAction.next,
        decoration: InputDecoration(labelText: 'Headline (optional)', isDense: true, border: OutlineInputBorder(borderRadius: Rd.field)),
      ),
      const SizedBox(height: Sp.xs),
      TextField(
        controller: _sub,
        maxLength: 80,
        textInputAction: TextInputAction.next,
        decoration: InputDecoration(labelText: 'Small text (optional)', isDense: true, border: OutlineInputBorder(borderRadius: Rd.field)),
      ),
      const SizedBox(height: Sp.xs),
      TextField(
        controller: _btn,
        maxLength: 20,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(labelText: 'Button text (optional)', isDense: true, border: OutlineInputBorder(borderRadius: Rd.field)),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.banner;
    final m = _meta(b.status);
    final canEdit = b.status == 'awaiting' || b.status == 'rejected' || (b.status == 'pending' && _editing);
    final now = DateTime.now();
    final due = b.status == 'awaiting' ? AuctionRules.deadlineOf(b.submitBy, now) : null;
    final live = b.status == 'approved' ? AuctionRules.deadlineOf(b.liveUntil, now) : null;
    final app = b.appName.isEmpty ? 'Your app' : b.appName;
    final String sub;
    switch (b.status) {
      case 'approved':
        sub = '$app is on the Home banner${live != null && !live.passed ? ' and stays ${live.text}' : ''}.';
        break;
      case 'pending':
        sub = 'An admin is checking your picture. You will get a notification.';
        break;
      case 'rejected':
        sub = 'Please send a different picture or text.';
        break;
      default:
        sub = '$app won with ${b.amount} points.';
    }
    final hasPicture = _picture.startsWith('https://');
    return AuctionCard(
      tone: m.tone,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          DsIconBadge(m.icon, size: 44, tone: m.tone),
          const SizedBox(width: Sp.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Semantics(header: true, child: Text(m.head, style: Ty.title)),
              const SizedBox(height: 2),
              Text(sub, style: Ty.small),
            ]),
          ),
          const SizedBox(width: Sp.sm),
          DsPill(m.pill, tone: m.tone),
        ]),
        if (due != null) ...[
          const SizedBox(height: Sp.md),
          InfoNote(
            icon: Icons.timer_outlined,
            tone: due.urgent ? Pal.warning : Pal.info,
            text: 'Add your picture ${due.text}. If you do not, the win is forfeited and your points come back.',
          ),
        ],
        if (b.status == 'rejected' && b.adminNote.isNotEmpty) ...[
          const SizedBox(height: Sp.md),
          InfoNote(icon: Icons.chat_bubble_outline_rounded, tone: Pal.danger, text: 'Admin note: ${b.adminNote}'),
        ],
        if (b.status == 'awaiting' && widget.config.winnerNote.isNotEmpty) ...[
          const SizedBox(height: Sp.sm),
          Text(widget.config.winnerNote, style: Ty.small),
        ],
        if (canEdit || _picture.isNotEmpty) ...[
          const SizedBox(height: Sp.md),
          _pictureBox(canEdit),
        ],
        if (canEdit) ...[
          const SizedBox(height: Sp.xs),
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(top: Sp.xs),
              shape: const Border(),
              collapsedShape: const Border(),
              title: Text('Headline and button (optional)', style: Ty.label),
              subtitle: Text('Shown on top of your picture', style: Ty.caption),
              children: [_fields()],
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => setState(() => _showLink = !_showLink),
              icon: const Icon(Icons.link_rounded, size: 18),
              label: Text(_showLink ? 'Hide picture link' : 'Use a picture link instead'),
            ),
          ),
          if (_showLink) ...[
            TextField(
              controller: _link,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                  labelText: 'Picture link (https)', isDense: true, border: OutlineInputBorder(borderRadius: Rd.field)),
            ),
            const SizedBox(height: Sp.sm),
          ],
          if (_error.isNotEmpty) ...[
            InfoNote(live: true, icon: Icons.error_outline_rounded, tone: Pal.danger, text: _error),
            const SizedBox(height: Sp.sm),
          ],
          FilledButton.icon(
            onPressed: (_sending || _uploading || !hasPicture) ? null : _send,
            icon: _sending
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                : const Icon(Icons.send_rounded),
            label: Text(_sending ? 'Sending...' : 'Send for approval'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Hit.min)),
          ),
          if (!hasPicture)
            Padding(
              padding: const EdgeInsets.only(top: Sp.xs + 2),
              child: Text('Add a picture to continue.', style: Ty.caption),
            ),
        ] else if (b.status == 'pending') ...[
          const SizedBox(height: Sp.xs),
          TextButton.icon(
            onPressed: () => setState(() => _editing = true),
            icon: const Icon(Icons.edit_rounded, size: 18),
            label: const Text('Change picture or text'),
          ),
        ],
      ]),
    );
  }
}

/// The empty picture slot: a clear target to tap, with the size tip the admin wrote.
class _EmptyPicture extends StatelessWidget {
  final String hint;
  const _EmptyPicture({required this.hint});

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1.9,
      child: Container(
        padding: const EdgeInsets.all(Sp.lg),
        decoration: BoxDecoration(
          color: Pal.field,
          borderRadius: Rd.of(Rd.xl),
          border: Border.all(color: Pal.accent.withOpacity(.5), width: 1.4),
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.add_photo_alternate_rounded, size: 38, color: Pal.accentText),
          const SizedBox(height: Sp.sm),
          Text('Tap to add your banner picture', textAlign: TextAlign.center, style: Ty.subtitle),
          if (hint.isNotEmpty) ...[
            const SizedBox(height: Sp.xs),
            Text(hint, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: Ty.caption),
          ],
        ]),
      ),
    );
  }
}

/// Close to the real Home banner, so the winner sees what people will see.
class _Preview extends StatelessWidget {
  final String image, title, subtitle, button;
  const _Preview({required this.image, required this.title, required this.subtitle, required this.button});

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1.9,
      child: ClipRRect(
        borderRadius: Rd.of(Rd.xl),
        child: Stack(fit: StackFit.expand, children: [
          if (image.isNotEmpty)
            SmartImage(image, width: double.infinity, height: double.infinity, radius: 0, px: 900)
          else
            Container(
              color: Pal.line,
              alignment: Alignment.center,
              child: Text('Your picture shows here', style: Ty.body),
            ),
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Color(0xB3000000)],
              ),
            ),
          ),
          Positioned(
            left: 10,
            top: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)),
              child: const Text('Sponsored', style: TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700)),
            ),
          ),
          Positioned(
            left: 14,
            right: 14,
            bottom: 12,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              if (title.trim().isNotEmpty)
                Text(title.trim(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
              if (subtitle.trim().isNotEmpty)
                Text(subtitle.trim(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
              if (button.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                    child: Text(button.trim(), style: const TextStyle(color: Colors.black87, fontSize: 12, fontWeight: FontWeight.w800)),
                  ),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}
