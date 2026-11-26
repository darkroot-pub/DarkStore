import 'package:flutter/material.dart';

import '../data/models/app_box_config.dart';
import '../data/models/app_model.dart';
import '../theme/palette.dart';
import 'app_icon.dart';
import 'developer_name_text.dart';
import 'wishlist_button.dart';

/// One app in the DarkStore "All apps" list: big icon, name + NEW/HOT/TOP tag, developer,
/// category / size / version chips, rating, the save heart and a Get button. The whole card is
/// tappable. Cards are light (no images except the icon) so a long list scrolls smoothly.
class DsAppRow extends StatelessWidget {
  final AppModel app;
  final String heroTag;
  final VoidCallback onTap;

  const DsAppRow({
    super.key,
    required this.app,
    required this.heroTag,
    required this.onTap,
  });

  static Color _tagColor(String tag) => switch (tag) {
        'NEW' => const Color(0xFF1FA971),
        'HOT' => const Color(0xFFE8743B),
        _ => const Color(0xFF7C5CE0),
      };

  @override
  Widget build(BuildContext context) {
    final tag = AppBoxConfig.tagFor(app);
    final chips = <String>[
      if (app.category.isNotEmpty) app.category,
      if (app.sizeLabel.isNotEmpty) app.sizeLabel,
      if (app.version.isNotEmpty) 'v${app.version}',
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(.05),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Material(
          color: Pal.surface,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Hero(
                    tag: heroTag,
                    child: Material(
                      color: Colors.transparent,
                      child: AppIcon(url: app.logo, size: 62, radius: 16, name: app.name),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                app.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: Pal.ink,
                                  letterSpacing: -.1,
                                ),
                              ),
                            ),
                            if (tag != null) ...[
                              const SizedBox(width: 6),
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  color: _tagColor(tag),
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  child: Text(
                                    tag,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                      letterSpacing: .4,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        DeveloperNameText(
                          app,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: Pal.sub),
                        ),
                        const SizedBox(height: 7),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (app.rating > 0)
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  color: Pal.star.withOpacity(.16),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        app.rating.toStringAsFixed(1),
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: Pal.ink,
                                        ),
                                      ),
                                      const SizedBox(width: 2),
                                      Icon(Icons.star_rounded, size: 12, color: Pal.star),
                                    ],
                                  ),
                                ),
                              ),
                            for (final c in chips)
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  color: Pal.soft,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                  child: Text(
                                    c,
                                    maxLines: 1,
                                    style: TextStyle(fontSize: 11, color: Pal.sub),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      WishlistButton(app.id, size: 22),
                      const SizedBox(height: 10),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: Pal.accent.withOpacity(.14),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                          child: Text(
                            'Get',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: Pal.accentText,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Small sort switch above the "All apps" list: Newest / Top rated / A-Z.
class DsSortBar extends StatelessWidget {
  final int selected;
  final ValueChanged<int> onChanged;

  const DsSortBar({super.key, required this.selected, required this.onChanged});

  static const labels = ['Newest', 'Top rated', 'A–Z'];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        children: [
          for (var i = 0; i < labels.length; i++)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                decoration: BoxDecoration(
                  color: i == selected ? Pal.accent : Pal.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: i == selected ? Pal.accent : Pal.line),
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => onChanged(i),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      child: Text(
                        labels[i],
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: i == selected ? Colors.white : Pal.sub,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
