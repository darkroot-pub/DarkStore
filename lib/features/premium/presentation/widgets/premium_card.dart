import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/state/premium_providers.dart';
import '../../../../core/state/premium_ui_provider.dart';
import '../../../../core/utils/providers.dart';
import '../../../../data/models/premium_ui_config.dart';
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

/// DarkStore Premium status card: benefits, status and (for members) the accent-colour picker.
/// The look, texts, benefits, extra blocks and colours come from the admin's `premiumUiConfig`
/// (see [PremiumUiConfig]); with no config it is exactly the built-in card.
class PremiumCard extends ConsumerWidget {
  /// Show the "Invite friends" shortcut (hidden on the referral screen itself).
  final bool showInviteButton;
  const PremiumCard({super.key, this.showInviteButton = true});

  static Future<void> _open(BuildContext context, String link) async {
    final l = link.trim();
    if (l.isEmpty) return;
    if (l.startsWith('/')) {
      context.push(l);
      return;
    }
    final u = Uri.tryParse(l.startsWith('http') ? l : 'https://$l');
    if (u != null) {
      try {
        await launchUrl(u, mode: LaunchMode.externalApplication);
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cfg = ref.watch(premiumUiProvider).valueOrNull ?? const PremiumUiConfig();
    final premium = ref.watch(isPremiumProvider);
    final user = ref.watch(currentUserProvider);
    final profile = user == null ? null : ref.watch(userProfileProvider(user.uid)).valueOrNull;
    final isAdmin = profile?.isAdmin == true;
    final gold = cfg.accent ?? Pal.gold;
    final selected = ref.watch(premiumThemeProvider);

    // ---- colours by card style ----
    final a = cfg.colorA ?? gold;
    final b = cfg.colorB ?? Color.lerp(a, const Color(0xFF6C5CE7), .6)!;
    final filled = cfg.cardStyle == 'gradient' || cfg.cardStyle == 'solid';
    final fillBase = cfg.cardStyle == 'solid' ? (cfg.colorA ?? Pal.surface) : a;
    final fg = cfg.textColor ??
        (filled ? (fillBase.computeLuminance() > .55 ? const Color(0xFF111827) : Colors.white) : Pal.ink);
    final sub = filled ? fg.withOpacity(.75) : Pal.sub;
    final mute = filled ? fg.withOpacity(.5) : Pal.mute;
    final lineC = filled ? fg.withOpacity(.25) : Pal.line;
    final onAccent = filled ? fg : gold; // accent colour used for icons / title on this background

    Color? bg;
    Gradient? grad;
    var border = premium ? gold : Pal.line;
    switch (cfg.cardStyle) {
      case 'gradient':
        final r = cfg.angle * math.pi / 180;
        grad = LinearGradient(
          begin: Alignment(-math.cos(r), -math.sin(r)),
          end: Alignment(math.cos(r), math.sin(r)),
          colors: [a, b],
        );
        border = Colors.transparent;
      case 'solid':
        bg = cfg.colorA ?? Pal.surface;
        border = Colors.transparent;
      case 'glass':
        bg = Pal.surface.withOpacity(.6);
        border = gold.withOpacity(.45);
      case 'outline':
        bg = Colors.transparent;
        border = gold;
      default: // tint = the built-in look
        bg = premium ? gold.withOpacity(Pal.dark ? 0.10 : 0.08) : Pal.surface;
    }
    if (cfg.borderColor != null) border = cfg.borderColor!;
    final radius = BorderRadius.circular(cfg.radius);
    final hasBorder = cfg.borderWidth > 0 && border != Colors.transparent;

    Widget blocksAt(String place) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final k in cfg.blocks)
            if (k.place == place && !(k.premiumOnly && !premium) && !(k.freeOnly && premium))
              _block(context, k, gold, fg, sub, onAccent),
        ]);

    final perks = cfg.perks.isNotEmpty
        ? cfg.perks
        : [for (final x in _benefits) PremiumPerk('', x[0], x[1])];
    final head = cfg.titleAlign == 'center' ? MainAxisAlignment.center : MainAxisAlignment.start;
    final titleColor = premium ? onAccent : fg;

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        blocksAt('top'),
        Row(
          mainAxisAlignment: head,
          children: [
            Icon(premiumIcon(cfg.icon, Icons.star_rounded), color: onAccent, size: 24),
            const SizedBox(width: 8),
            if (cfg.titleAlign == 'center')
              Flexible(child: _title(cfg, titleColor))
            else
              Expanded(child: _title(cfg, titleColor)),
            if (cfg.showBadge && (premium ? cfg.badgeActive : cfg.badgeInactive).isNotEmpty)
              Container(
                margin: EdgeInsets.only(left: cfg.titleAlign == 'center' ? 8 : 0),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: (premium ? onAccent : sub).withOpacity(0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  premium ? cfg.badgeActive : cfg.badgeInactive,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: premium ? onAccent : sub),
                ),
              ),
          ],
        ),
        if ((premium ? cfg.introActive : cfg.introFree).isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(premium ? cfg.introActive : cfg.introFree,
              textAlign: cfg.titleAlign == 'center' ? TextAlign.center : TextAlign.start,
              style: TextStyle(fontSize: 12, color: fg, height: 1.35)),
        ],
        if (cfg.showBenefits) ...[
          const SizedBox(height: 14),
          if (cfg.benefitsTitle.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(cfg.benefitsTitle, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: fg)),
            ),
          _perks(cfg, perks, premium, onAccent, fg, sub, mute, lineC),
        ],
        blocksAt('afterBenefits'),
        if (cfg.showStatus) ...[
          Divider(height: 22, color: lineC),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(cfg.statusTitle, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: fg)),
                    Text(
                      isAdmin ? 'Premium is always active for admins' : (premium ? cfg.statusActive : cfg.statusFree),
                      style: TextStyle(fontSize: 11, color: sub),
                    ),
                  ],
                ),
              ),
              Icon(premium ? Icons.check_circle : Icons.lock, color: premium ? onAccent : mute, size: 26),
            ],
          ),
        ],
        if (!premium && showInviteButton && cfg.ctaShow) ...[
          const SizedBox(height: 12),
          _cta(context, cfg, gold, filled, fg),
        ],
        if (premium && cfg.engineShow) ...[
          Divider(height: 24, color: lineC),
          Text(cfg.engineTitle,
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1, color: onAccent)),
          if (cfg.engineSubtitle.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(cfg.engineSubtitle, style: TextStyle(fontSize: 11, color: sub)),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              if (!cfg.hideBuiltInSwatches)
                for (final t in kPremiumThemes) _swatch(ref, t[0] as String, t[1] as String, Color(t[2] as int), selected, fg),
              for (final x in cfg.extraSwatches) _swatch(ref, customThemeId(x.$2), x.$1, x.$2, selected, fg),
              if (cfg.allowCustomColor) _customSwatch(context, ref, selected, fg),
            ],
          ),
        ],
        blocksAt('bottom'),
      ],
    );

    return Container(
      clipBehavior: Clip.antiAlias,
      padding: EdgeInsets.all(cfg.padding),
      decoration: BoxDecoration(
        color: bg,
        gradient: grad,
        borderRadius: radius,
        border: hasBorder ? Border.all(color: border, width: cfg.borderWidth) : null,
        image: cfg.bgImage.startsWith('http')
            ? DecorationImage(image: NetworkImage(cfg.bgImage), fit: BoxFit.cover, opacity: cfg.bgOpacity)
            : null,
        boxShadow: [
          if (cfg.shadow) BoxShadow(color: Colors.black.withOpacity(.14), blurRadius: 18, offset: const Offset(0, 6)),
          if (cfg.glow) BoxShadow(color: gold.withOpacity(.45), blurRadius: 26, spreadRadius: 1),
        ],
      ),
      child: content,
    );
  }

  Widget _title(PremiumUiConfig cfg, Color color) => Text(
        cfg.title,
        textAlign: cfg.titleAlign == 'center' ? TextAlign.center : TextAlign.start,
        style: TextStyle(fontWeight: FontWeight.w900, fontSize: cfg.titleSize, letterSpacing: 0.5, color: color),
      );

  Widget _perks(PremiumUiConfig cfg, List<PremiumPerk> perks, bool premium, Color accent, Color fg, Color sub,
      Color mute, Color lineC) {
    IconData ic(PremiumPerk p) =>
        p.icon.isNotEmpty ? premiumIcon(p.icon, Icons.check_circle) : (premium ? Icons.check_circle : Icons.lock_outline);
    if (cfg.benefitsLayout == 'chips') {
      return Wrap(spacing: 8, runSpacing: 8, children: [
        for (final p in perks)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: (premium ? accent : mute).withOpacity(.12),
              borderRadius: BorderRadius.circular(99),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(ic(p), size: 14, color: premium ? accent : mute),
              const SizedBox(width: 6),
              Text(p.title, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: fg)),
            ]),
          ),
      ]);
    }
    if (cfg.benefitsLayout == 'grid') {
      return LayoutBuilder(builder: (_, k) {
        final w = (k.maxWidth - 10) / 2;
        return Wrap(spacing: 10, runSpacing: 10, children: [
          for (final p in perks)
            Container(
              width: w,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: (premium ? accent : mute).withOpacity(.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: lineC),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(ic(p), size: 20, color: premium ? accent : mute),
                const SizedBox(height: 6),
                Text(p.title, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: fg)),
                if (p.desc.isNotEmpty)
                  Text(p.desc, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: sub)),
              ]),
            ),
        ]);
      });
    }
    return Column(children: [
      for (final p in perks)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(ic(p), size: 18, color: premium ? accent : mute),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.title, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: fg)),
                if (p.desc.isNotEmpty) Text(p.desc, style: TextStyle(fontSize: 11, color: sub)),
              ]),
            ),
          ]),
        ),
    ]);
  }

  Widget _cta(BuildContext context, PremiumUiConfig cfg, Color gold, bool filled, Color fg) {
    final icon = const Icon(Icons.card_giftcard_outlined);
    void go() => _open(context, cfg.ctaLink);
    switch (cfg.ctaStyle) {
      case 'filled':
        return FilledButton.icon(
          onPressed: go,
          icon: icon,
          label: Text(cfg.ctaText),
          style: FilledButton.styleFrom(
              backgroundColor: filled ? fg : gold,
              foregroundColor: filled ? (fg.computeLuminance() > .5 ? Colors.black : Colors.white) : Colors.black,
              minimumSize: const Size.fromHeight(44)),
        );
      case 'text':
        return TextButton.icon(
            onPressed: go, icon: icon, label: Text(cfg.ctaText), style: TextButton.styleFrom(foregroundColor: filled ? fg : gold));
      default:
        return OutlinedButton.icon(
          onPressed: go,
          icon: icon,
          label: Text(cfg.ctaText),
          style: OutlinedButton.styleFrom(
              foregroundColor: filled ? fg : gold,
              side: BorderSide(color: filled ? fg : gold),
              minimumSize: const Size.fromHeight(44)),
        );
    }
  }

  Widget _block(BuildContext context, PremiumBlock k, Color gold, Color fg, Color sub, Color accent) {
    final al = k.align == 'center' ? CrossAxisAlignment.center : (k.align == 'end' ? CrossAxisAlignment.end : CrossAxisAlignment.start);
    final ta = k.align == 'center' ? TextAlign.center : (k.align == 'end' ? TextAlign.end : TextAlign.start);
    final c = k.color ?? fg;
    switch (k.type) {
      case 'space':
        return SizedBox(height: k.height.clamp(4, 80).toDouble());
      case 'divider':
        return Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Divider(height: 1, color: (k.color ?? sub).withOpacity(.4)));
      case 'image':
        if (!k.imageUrl.startsWith('http')) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: GestureDetector(
            onTap: k.link.isEmpty ? null : () => _open(context, k.link),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(k.imageUrl, height: k.height, width: double.infinity, fit: BoxFit.cover,
                  cacheWidth: 720,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink()),
            ),
          ),
        );
      case 'button':
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Align(
            alignment: k.align == 'center' ? Alignment.center : (k.align == 'end' ? Alignment.centerRight : Alignment.centerLeft),
            child: FilledButton.tonalIcon(
              onPressed: k.link.isEmpty ? null : () => _open(context, k.link),
              icon: Icon(premiumIcon(k.icon, Icons.open_in_new_rounded), size: 18),
              label: Text(k.buttonText.isEmpty ? (k.title.isEmpty ? 'Open' : k.title) : k.buttonText),
              style: FilledButton.styleFrom(foregroundColor: k.color ?? accent),
            ),
          ),
        );
      default: // text
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Column(crossAxisAlignment: al, children: [
            if (k.title.isNotEmpty)
              Text(k.title, textAlign: ta, style: TextStyle(fontSize: k.size + 1, fontWeight: FontWeight.w800, color: c)),
            if (k.text.isNotEmpty)
              Text(k.text,
                  textAlign: ta,
                  style: TextStyle(fontSize: k.size, height: 1.4, fontWeight: k.bold ? FontWeight.w700 : FontWeight.w400, color: c)),
          ]),
        );
    }
  }

  Widget _swatch(WidgetRef ref, String id, String name, Color color, String selected, Color fg) {
    final on = selected == id;
    return Semantics(
      button: true,
      selected: on,
      label: name,
      child: GestureDetector(
        onTap: () => ref.read(premiumThemeProvider.notifier).setTheme(id),
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
            border: Border.all(color: on ? fg : Colors.transparent, width: 3),
          ),
          child: on ? const Icon(Icons.check, size: 18, color: Colors.black87) : null,
        ),
      ),
    );
  }

  Widget _customSwatch(BuildContext context, WidgetRef ref, String selected, Color fg) {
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
            await ref.read(premiumThemeProvider.notifier).setTheme(customThemeId(c));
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
            border: Border.all(color: isCustom ? fg : Colors.transparent, width: 3),
          ),
          child: Icon(isCustom ? Icons.check : Icons.add, size: 18, color: Colors.white),
        ),
      ),
    );
  }
}
