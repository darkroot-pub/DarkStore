import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/state/announce_provider.dart';
import '../../../../core/utils/open_link.dart';
import '../../../../data/models/support_config.dart';
import '../../../../theme/palette.dart';
import '../../../../widgets/store_scaffold.dart';
import '../../../../widgets/support_buttons.dart';

/// Help centre: the admin's FAQ (admin panel -> Help / FAQ) and the support contact
/// buttons (admin panel -> Support). Works with saved data when offline.
class HelpScreen extends ConsumerWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final support = ref.watch(supportProvider).valueOrNull ?? const SupportConfig();
    final faq = ref.watch(faqProvider).valueOrNull;
    final items = faq?.items ?? const [];
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: StoreBackground(
        child: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 16, 0),
              child: Row(children: [
                IconButton(
                  tooltip: 'Back',
                  onPressed: () => context.canPop() ? context.pop() : context.go('/apps'),
                  icon: Icon(Icons.arrow_back_rounded, color: Pal.ink),
                ),
                Expanded(
                  child: Text(ref.tr('help_title'),
                      style: TextStyle(color: Pal.ink, fontSize: 20, fontWeight: FontWeight.w800)),
                ),
              ]),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                children: [
                  if (items.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Text(ref.tr('help_empty'),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Pal.sub, height: 1.4)),
                    )
                  else
                    for (final it in items)
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          color: Pal.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Pal.line),
                        ),
                        child: Theme(
                          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                          child: ExpansionTile(
                            tilePadding: const EdgeInsets.symmetric(horizontal: 16),
                            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                            expandedCrossAxisAlignment: CrossAxisAlignment.start,
                            title: Text(it.q,
                                style: TextStyle(color: Pal.ink, fontWeight: FontWeight.w700, fontSize: 15)),
                            children: [
                              Text(it.a, style: TextStyle(color: Pal.sub, height: 1.45, fontSize: 14)),
                            ],
                          ),
                        ),
                      ),
                  const SizedBox(height: 8),
                  Text(ref.tr('help_contact'),
                      style: TextStyle(color: Pal.ink, fontSize: 16, fontWeight: FontWeight.w800)),
                  if (support.responseNote.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(support.responseNote, style: TextStyle(color: Pal.sub, fontSize: 13)),
                    ),
                  SupportButtons(
                    cfg: support,
                    telegramText: ref.tr('help_tg'),
                    emailText: ref.tr('help_email'),
                    websiteText: ref.tr('help_web'),
                    copiedText: ref.tr('help_copied'),
                  ),
                  if (support.privacyUrl.isNotEmpty || support.termsUrl.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: Wrap(spacing: 8, children: [
                        if (support.privacyUrl.isNotEmpty)
                          TextButton(
                            onPressed: () => openLink(context, support.privacyUrl, copiedText: ref.tr('help_copied')),
                            child: Text(ref.tr('help_privacy')),
                          ),
                        if (support.termsUrl.isNotEmpty)
                          TextButton(
                            onPressed: () => openLink(context, support.termsUrl, copiedText: ref.tr('help_copied')),
                            child: Text(ref.tr('help_terms')),
                          ),
                      ]),
                    ),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
