import 'package:flutter/material.dart';

import '../../../../core/services/image_upload_service.dart';
import '../../../../core/services/notifier_api.dart';
import '../../../../theme/palette.dart';
import '../../../../widgets/smart_image.dart';
import '../../data/auction_models.dart';
import 'auction_parts.dart';

/// The winner's card: upload the banner picture, see the live preview, follow the admin's review.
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
    for (final c in [_title, _sub, _btn]) {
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

  Future<void> _pick() async {
    setState(() {
      _uploading = true;
      _error = '';
    });
    try {
      final url = await ImageUploadService.instance.pickAndUpload(folder: 'submissions');
      if (!mounted) return;
      if (url != null && url.isNotEmpty) _image = url;
    } catch (e) {
      if (mounted) _error = 'Upload failed. Check your connection or paste an image link instead.';
    }
    if (mounted) setState(() => _uploading = false);
  }

  Future<void> _send() async {
    final url = _link.text.trim().isNotEmpty ? _link.text.trim() : _image;
    if (!url.startsWith('https://')) {
      setState(() => _error = 'Add a banner picture first (upload one or paste a https link).');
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
      _editing = false;
      widget.onChanged();
    } else {
      setState(() => _error = '${r['message'] ?? 'Could not send the banner.'}');
    }
  }

  String _deadline(String iso) {
    final d = DateTime.tryParse(iso)?.toLocal();
    if (d == null) return '';
    final left = d.difference(DateTime.now()).inHours;
    if (left <= 0) return 'soon';
    return left >= 48 ? 'in ${left ~/ 24} days' : 'in $left h';
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.banner;
    final canEdit = b.status == 'awaiting' || b.status == 'rejected' || (b.status == 'pending' && _editing);
    final String head;
    final Color tone;
    switch (b.status) {
      case 'approved':
        head = 'Your banner is live';
        tone = const Color(0xFF22C55E);
        break;
      case 'pending':
        head = 'Waiting for approval';
        tone = const Color(0xFFF59E0B);
        break;
      case 'rejected':
        head = 'Banner needs changes';
        tone = const Color(0xFFEF4444);
        break;
      default:
        head = 'You won! Upload your banner';
        tone = const Color(0xFFF5B301);
    }
    return AuctionCard(
      border: tone.withOpacity(.6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CardTitle(Icons.emoji_events_rounded, head),
        const SizedBox(height: 6),
        Text(
          b.status == 'approved'
              ? '${b.appName.isEmpty ? 'Your app' : b.appName} is on the Home banner.'
              : b.status == 'pending'
                  ? 'An admin is checking your picture. You will get a notification.'
                  : b.status == 'rejected'
                      ? (b.adminNote.isEmpty ? 'Please upload a different picture.' : b.adminNote)
                      : '${b.appName.isEmpty ? 'Your app' : b.appName} won with ${b.amount} points. '
                          'Upload the picture ${_deadline(b.submitBy)}, or the win is forfeited and your points come back.',
          style: TextStyle(color: Pal.sub, height: 1.4),
        ),
        if (_image.isNotEmpty || canEdit) ...[
          const SizedBox(height: 12),
          _Preview(image: _link.text.trim().startsWith('https://') ? _link.text.trim() : _image, title: _title.text, subtitle: _sub.text, button: _btn.text),
        ],
        if (canEdit) ...[
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _uploading || _sending ? null : _pick,
                icon: _uploading
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.image_rounded),
                label: Text(_image.isEmpty ? 'Upload picture' : 'Change picture'),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          TextField(
            controller: _link,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
                labelText: 'or paste a picture link (https)', isDense: true, border: OutlineInputBorder()),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _title,
            maxLength: 40,
            decoration: const InputDecoration(labelText: 'Headline (optional)', isDense: true, border: OutlineInputBorder()),
          ),
          TextField(
            controller: _sub,
            maxLength: 80,
            decoration: const InputDecoration(labelText: 'Small text (optional)', isDense: true, border: OutlineInputBorder()),
          ),
          TextField(
            controller: _btn,
            maxLength: 20,
            decoration: const InputDecoration(labelText: 'Button text (optional)', isDense: true, border: OutlineInputBorder()),
          ),
          if (widget.config.bannerSize.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text('Picture size: ${widget.config.bannerSize}', style: TextStyle(color: Pal.sub, fontSize: 12)),
            ),
          if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(_error, style: const TextStyle(color: Color(0xFFEF4444), fontSize: 12.5)),
            ),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _sending || _uploading ? null : _send,
              icon: _sending
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                  : const Icon(Icons.send_rounded),
              label: const Text('Send for approval'),
            ),
          ),
        ] else if (b.status == 'pending') ...[
          const SizedBox(height: 8),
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

/// Close to the real Home banner, so the winner sees what people will see.
class _Preview extends StatelessWidget {
  final String image, title, subtitle, button;
  const _Preview({required this.image, required this.title, required this.subtitle, required this.button});

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1.9,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Stack(fit: StackFit.expand, children: [
          if (image.isNotEmpty)
            SmartImage(image, width: double.infinity, height: double.infinity, radius: 0, px: 900)
          else
            Container(
              color: Pal.line,
              alignment: Alignment.center,
              child: Text('Your picture shows here', style: TextStyle(color: Pal.sub)),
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
