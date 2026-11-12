import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/state/premium_providers.dart';
import '../../../../core/utils/providers.dart';
import '../../../../theme/palette.dart';
import 'color_picker_dialog.dart';

const _benefits = <List<String>>[
  ['Custom Accent Theme', 'Start with Premium Blue, pick a signature look, or mix your own custom colour.'],
  ['Premium Badge', 'A gold badge next to your name on reviews and profile, visible to everyone.'],
  ['Highlighted Reviews', 'Your reviews stand out with a gold accent in every app\'s review list.'],
  ['Ad-light catalog', 'Hide promotional ad badges on app cards while browsing the store.'],
  ['Priority support chat', 'Message developers with a premium indicator so they can prioritise replies.'],
  ['Smart catalogue filters', 'Ad-free and Under 25 MB filters inside every category list.'],
  ['Private app notes', 'Write a private note on any app (compatibility, reminders). Saved on your phone, only you see it.'],
  ['Unlimited saved apps', 'Free members can save 10 apps for later; Premium saves without a limit.'],
  ['Early feature access', 'Try new DarkStore tools (collections, update center) as they roll out.'],
];

/// DarkStore Premium status card: benefits, status and (for members) the
/// accent-colour picker — the Kotlin "DARKSTORE PREMIUM" card.
class PremiumCard extends ConsumerWidget {
  /// Show the "Invite friends" shortcut (hidden on the referral screen itself).
  final bool showInviteButton;
  const PremiumCard({super.key, this.showInviteButton = true});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final premium = ref.watch(isPremiumProvider);
    final user = ref.watch(currentUserProvider);
    final profile = user == null
        ? null
        : ref.watch(userProfileProvider(user.uid)).valueOrNull;
    final isAdmin = profile?.isAdmin == true;
    final gold = Pal.gold;
    final selected = ref.watch(premiumThemeProvider);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: premium
            ? gold.withOpacity(Pal.dark ? 0.10 : 0.08)
            : Pal.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: premium ? gold : Pal.line, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.star_rounded, color: gold, size: 24),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'DARKSTORE PREMIUM',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                    letterSpacing: 0.5,
                    color: premium ? gold : Pal.ink,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: (premium ? gold : Pal.sub).withOpacity(0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  premium ? 'ACTIVE MEMBER' : 'STANDARD TIER',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    color: premium ? gold : Pal.sub,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            premium
                ? 'Thank you for being a Premium member! Your badge and highlighted reviews are visible to everyone.'
                : 'Premium is never free. Earn it by inviting friends, or get it from the DarkStore admin.',
            style: TextStyle(fontSize: 12, color: Pal.ink, height: 1.35),
          ),
          const SizedBox(height: 14),
          for (final b in _benefits)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    premium ? Icons.check_circle : Icons.lock_outline,
                    size: 18,
                    color: premium ? gold : Pal.mute,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(b[0],
                            style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                                color: Pal.ink)),
                        Text(b[1],
                            style: TextStyle(fontSize: 11, color: Pal.sub)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          const Divider(height: 22),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Premium Membership Status',
                        style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                            color: Pal.ink)),
                    Text(
                      isAdmin
                          ? 'Premium is always active for admins'
                          : premium
                              ? 'Premium features active'
                              : 'Locked - invite friends to unlock Premium',
                      style: TextStyle(fontSize: 11, color: Pal.sub),
                    ),
                  ],
                ),
              ),
              Icon(premium ? Icons.check_circle : Icons.lock,
                  color: premium ? gold : Pal.mute, size: 26),
            ],
          ),
          if (!premium && showInviteButton) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => context.push('/referral'),
              icon: const Icon(Icons.card_giftcard_outlined),
              label: const Text('Invite friends to unlock'),
              style: OutlinedButton.styleFrom(
                foregroundColor: gold,
                side: BorderSide(color: gold),
                minimumSize: const Size.fromHeight(44),
              ),
            ),
          ],
          if (premium) ...[
            const Divider(height: 24),
            Text(
              'PREMIUM CUSTOM STYLING ENGINE',
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1,
                  color: gold),
            ),
            const SizedBox(height: 4),
            Text(
              "Change the store's accent and highlight colour everywhere.",
              style: TextStyle(fontSize: 11, color: Pal.sub),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final t in kPremiumThemes)
                  Semantics(
                    button: true,
                    selected: selected == t[0],
                    label: t[1] as String,
                    child: GestureDetector(
                      onTap: () => ref
                          .read(premiumThemeProvider.notifier)
                          .setTheme(t[0] as String),
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(t[2] as int),
                          border: Border.all(
                            color: selected == t[0] ? Pal.ink : Colors.transparent,
                            width: 3,
                          ),
                        ),
                        child: selected == t[0]
                            ? const Icon(Icons.check,
                                size: 18, color: Colors.black87)
                            : null,
                      ),
                    ),
                  ),
                _customSwatch(context, ref, selected),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _customSwatch(BuildContext context, WidgetRef ref, String selected) {
    final isCustom = selected.startsWith(kCustomPrefix);
    final current = isCustom ? Pal.accent : const Color(0xFF2563EB);
    return Semantics(
      button: true,
      selected: isCustom,
      label: 'Custom colour',
      child: GestureDetector(
        onTap: () async {
          final c = await showCustomColorDialog(context, current);
          if (c != null) {
            await ref
                .read(premiumThemeProvider.notifier)
                .setTheme(customThemeId(c));
          }
        },
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: isCustom
                ? null
                : const SweepGradient(colors: [
                    Color(0xFFEF4444),
                    Color(0xFFF59E0B),
                    Color(0xFF22C55E),
                    Color(0xFF06B6D4),
                    Color(0xFF6366F1),
                    Color(0xFFEC4899),
                    Color(0xFFEF4444),
                  ]),
            color: isCustom ? current : null,
            border: Border.all(
                color: isCustom ? Pal.ink : Colors.transparent, width: 3),
          ),
          child: Icon(isCustom ? Icons.check : Icons.add,
              size: 18, color: Colors.white),
        ),
      ),
    );
  }
}
