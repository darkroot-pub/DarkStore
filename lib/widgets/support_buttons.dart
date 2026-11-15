import 'package:flutter/material.dart';

import '../core/utils/open_link.dart';
import '../data/models/support_config.dart';

/// Contact buttons built from the admin's support settings (Telegram first, then
/// e-mail, website and one custom link). Used on the suspension page and in Help.
/// [dark] draws them for the dark suspension page.
class SupportButtons extends StatelessWidget {
  final SupportConfig cfg;
  final bool dark;
  final String telegramText;
  final String emailText;
  final String websiteText;
  final String copiedText;
  const SupportButtons({
    super.key,
    required this.cfg,
    this.dark = false,
    this.telegramText = 'Contact support on Telegram',
    this.emailText = 'E-mail support',
    this.websiteText = 'Website',
    this.copiedText = 'Link copied',
  });

  @override
  Widget build(BuildContext context) {
    final fg = dark ? Colors.white : null;
    Widget btn(IconData icon, String label, String url, {bool primary = false}) {
      final child = Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: 10),
          Flexible(child: Text(label, textAlign: TextAlign.center)),
        ],
      );
      final onTap = () => openLink(context, url, copiedText: copiedText);
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: SizedBox(
          width: double.infinity,
          child: primary
              ? FilledButton(
                  onPressed: onTap,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                    backgroundColor: const Color(0xFF229ED9),
                    foregroundColor: Colors.white,
                  ),
                  child: child,
                )
              : OutlinedButton(
                  onPressed: onTap,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    foregroundColor: fg,
                    side: BorderSide(color: dark ? Colors.white30 : Colors.black26),
                  ),
                  child: child,
                ),
        ),
      );
    }

    return Column(
      children: [
        if (cfg.hasTelegram)
          btn(Icons.send_rounded, '$telegramText  ${cfg.telegramLabel}', cfg.telegramLink, primary: true),
        if (cfg.hasEmail) btn(Icons.mail_outline_rounded, '$emailText  ${cfg.email}', 'mailto:${cfg.email}'),
        if (cfg.website.isNotEmpty) btn(Icons.language_rounded, websiteText, cfg.website),
        if (cfg.extraUrl.isNotEmpty && cfg.extraLabel.isNotEmpty)
          btn(Icons.link_rounded, cfg.extraLabel, cfg.extraUrl),
      ],
    );
  }
}
