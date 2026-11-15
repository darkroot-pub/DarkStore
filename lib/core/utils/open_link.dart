import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens [url] in the browser / Telegram. If the phone cannot open it, the link is
/// copied instead and a short message says so, so the person is never stuck.
Future<void> openLink(BuildContext context, String url, {String copiedText = 'Link copied'}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final u = Uri.tryParse(url.trim());
  var ok = false;
  if (u != null && (u.scheme == 'https' || u.scheme == 'http' || u.scheme == 'mailto')) {
    try {
      ok = await launchUrl(u, mode: LaunchMode.externalApplication);
    } catch (_) {
      ok = false;
    }
  }
  if (!ok) {
    try {
      await Clipboard.setData(ClipboardData(text: url.trim()));
    } catch (_) {}
    messenger?.showSnackBar(SnackBar(content: Text(copiedText)));
  }
}
