import 'package:flutter/rendering.dart' show FloatingHeaderSnapConfiguration;
import 'package:cached_network_image/cached_network_image.dart';
import 'app_icon.dart';
import 'rank_badge.dart';
import '../core/services/voice_search_service.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/l10n/l10n.dart';
import '../core/state/announce_provider.dart';
import '../core/state/premium_providers.dart';
import '../data/models/app_box_config.dart';
import '../core/utils/providers.dart';
import '../theme/palette.dart';
import 'tappable.dart';
import 'wishlist_entry.dart';

/// Soft blue → lavender gradient used across DarkStore screens.
class StoreBackground extends StatelessWidget {
  final Widget child;
  const StoreBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Pal.bgTop, Pal.bgMid1, Pal.bgMid2, Pal.bgBottom],
          stops: const [0.0, 0.35, 0.7, 1.0],
        ),
      ),
      child: child,
    );
  }
}

class StoreHeader extends ConsumerWidget {
  final VoidCallback? onNotifications;
  final VoidCallback? onSettings;
  final VoidCallback? onProfile;
  final String? profilePhotoUrl;

  const StoreHeader({
    super.key,
    this.onNotifications,
    this.onSettings,
    this.onProfile,
    this.profilePhotoUrl,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final profile = (user != null && !user.isAnonymous)
        ? ref.watch(userProfileProvider(user.uid)).valueOrNull
        : null;
    final photo = (profilePhotoUrl != null && profilePhotoUrl!.isNotEmpty)
        ? profilePhotoUrl!
        : ((profile?.profilePhotoUrl.isNotEmpty ?? false)
            ? profile!.profilePhotoUrl
            : (user?.photoURL ?? ''));
    final premium = ref.watch(isPremiumProvider);
    final notices = ref.watch(noticesProvider).valueOrNull ?? const [];
    final read = ref.watch(readNoticeIdsProvider);
    final unread = notices.where((n) => !read.contains(n.id)).length;

    return Padding(
      // 2dp top/bottom: the header is 54dp tall and its buttons are now 48dp touch targets
      padding: const EdgeInsets.fromLTRB(16, 2, 8, 2),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.asset(
              'assets/branding/logo_mark.png',
              width: 42,
              height: 42,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: 'DARK ',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 19,
                          letterSpacing: 0.8,
                          color: Pal.ink,
                        ),
                      ),
                      TextSpan(
                        text: 'STORE',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 19,
                          letterSpacing: 0.8,
                          color: Pal.accentText,
                        ),
                      ),
                    ],
                  ),
                  maxLines: 1,
                ),
                Text(
                  ref.tr('tagline'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: Pal.sub,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          Badge(
            isLabelVisible: unread > 0,
            smallSize: 9,
            child: _circleBtn(Icons.notifications_none_rounded, onNotifications,
                ref.tr('notif_title')),
          ),
          const SizedBox(width: 4),
          _circleBtn(Icons.settings_outlined, onSettings, ref.tr('ui_settings')),
          const SizedBox(width: 4),
          Tappable(
            radius: BorderRadius.circular(24),
            label: ref.tr('nav_Profile'),
            minSize: Hit.min,
            onTap: onProfile,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: premium ? Pal.gold : Pal.surface,
                  width: premium ? 2.5 : 2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.08),
                    blurRadius: 6,
                  ),
                ],
                image: photo.startsWith('http')
                    ? DecorationImage(
                        image: CachedNetworkImageProvider(photo),
                        fit: BoxFit.cover,
                      )
                    : null,
                color: Pal.accent,
              ),
              child: photo.startsWith('http')
                  ? null
                  : const Icon(Icons.person, color: Colors.white, size: 22),
            ),
          ),
        ],
      ),
    );
  }

  /// 40dp look inside a 48dp touch target, with a spoken name (the icon alone says nothing).
  Widget _circleBtn(IconData icon, VoidCallback? onTap, String label) {
    return Tappable(
      radius: BorderRadius.circular(24),
      label: label,
      minSize: Hit.min,
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: Pal.surface,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Icon(icon, color: Pal.sub, size: 22),
      ),
    );
  }
}

/// A box that slides away when the user scrolls down and floats back in as
/// soon as they scroll up (no need to return to the top first).
class SliverFloatingBox extends StatefulWidget {
  final Widget child;
  final double extent;
  const SliverFloatingBox({super.key, required this.child, required this.extent});

  @override
  State<SliverFloatingBox> createState() => _SliverFloatingBoxState();
}

class _SliverFloatingBoxState extends State<SliverFloatingBox>
    with SingleTickerProviderStateMixin {
  @override
  Widget build(BuildContext context) {
    return SliverPersistentHeader(
      floating: true,
      delegate: _FloatingBoxDelegate(widget.child, widget.extent, vsync: this),
    );
  }
}

/// The DARK STORE header as a floating box.
class SliverStoreHeader extends StatelessWidget {
  final Widget header;
  const SliverStoreHeader({super.key, required this.header});

  static const double extent = 54;

  @override
  Widget build(BuildContext context) =>
      SliverFloatingBox(extent: extent, child: header);
}

class _FloatingBoxDelegate extends SliverPersistentHeaderDelegate {
  final Widget child;
  final double extent;
  final TickerProvider _vsync;

  _FloatingBoxDelegate(this.child, this.extent, {required TickerProvider vsync})
      : _vsync = vsync;

  @override
  TickerProvider get vsync => _vsync;

  @override
  double get minExtent => 0;
  @override
  double get maxExtent => extent;

  @override
  FloatingHeaderSnapConfiguration? get snapConfiguration =>
      FloatingHeaderSnapConfiguration(
        curve: Curves.easeOutCubic,
        duration: const Duration(milliseconds: 220),
      );

  @override
  Widget build(
      BuildContext context, double shrinkOffset, bool overlapsContent) {
    final t = (shrinkOffset / maxExtent).clamp(0.0, 1.0);
    final full = OverflowBox(
      alignment: Alignment.bottomCenter,
      minHeight: maxExtent,
      maxHeight: maxExtent,
      child: SizedBox(height: maxExtent, child: Center(child: child)),
    );
    // When the header slides back in over the feed it must hide what is under it (before, the shelves
    // showed through and overlapped the title and search bar).
    final solid = overlapsContent || t > 0;
    return ClipRect(
      child: ColoredBox(
        color: solid ? Pal.bgTop : Colors.transparent,
        child: t == 0 ? full : Opacity(opacity: 1 - t, child: full),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _FloatingBoxDelegate old) => true;
}

class StoreSearchBar extends ConsumerWidget {
  final VoidCallback? onTap;
  final String hint;

  /// When set, a round heart button with the number of saved apps sits next to the search field.
  final VoidCallback? onWishlist;
  const StoreSearchBar({
    super.key,
    this.onTap,
    this.hint = 'Search apps & games…',
    this.onWishlist,
  });

  Future<void> _voice(BuildContext context, WidgetRef ref) async {
    final lang = ref.read(languageProvider);
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    try {
      final text = await VoiceSearchService.listen(
          lang: lang, prompt: L10n.get('voice_prompt', lang));
      if (text == null) return;
      router.push('/search?q=${Uri.encodeQueryComponent(text)}');
    } catch (_) {
      messenger.showSnackBar(
          SnackBar(content: Text(L10n.get('voice_missing', lang))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final field = _field(context, ref);
    final open = onWishlist;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: open == null
          ? field
          : Row(children: [
              Expanded(child: field),
              const SizedBox(width: 10),
              WishlistEntry(onTap: open),
            ]),
    );
  }

  Widget _field(BuildContext context, WidgetRef ref) {
    return Tappable(
      radius: BorderRadius.circular(28), label: ref.tr('ui_search_apps'),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.only(left: 16, right: 4),
        height: 48,
        decoration: BoxDecoration(
          color: Pal.surface,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: Pal.line, width: 1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(Pal.dark ? 0.10 : 0.05),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Icon(Icons.search, color: Pal.sub, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                hint,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Pal.sub,
                  fontSize: 15,
                ),
              ),
            ),
            IconButton(
              tooltip: L10n.get('voice_prompt', ref.read(languageProvider)),
              onPressed: () => _voice(context, ref),
              icon: Icon(Icons.mic_none_rounded,
                  color: Pal.sub, size: 24),
            ),
          ],
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String title;
  final VoidCallback? onMore;
  const SectionTitle(this.title, {super.key, this.onMore});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.xl, Sp.lg, Sp.sm),
      child: Row(
        children: [
          // small accent bar: gives every shelf a clear start
          ExcludeSemantics(
            child: Container(
              width: 4,
              height: 20,
              margin: const EdgeInsets.only(right: 10),
              decoration: BoxDecoration(
                color: Pal.accent,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          Expanded(
            // announced as a heading, so a screen reader can jump from shelf to shelf
            child: Semantics(header: true, child: Text(title, style: Ty.title)),
          ),
          if (onMore != null)
            Tappable(
              radius: BorderRadius.circular(Rd.sm),
              minSize: Hit.min,
              label: L10n.format(tr('ui_see_all_x'), [title]),
              onTap: onMore,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
                child: ExcludeSemantics(
                  child: Text(
                    tr('more_arrow'),
                    style: TextStyle(
                      color: Pal.accentText,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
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

/// App card used by the shelves and grids. Its look comes from the admin's "App box" settings
/// (`appBoxUiConfig`); with no settings it is the original card.
class AppTileCard extends ConsumerWidget {
  final String name;
  final String logo;
  final String subtitle;
  final double? rating;
  final VoidCallback? onTap;
  final String? heroTag;

  /// Small corner label (NEW / HOT / TOP), shown only when the admin turns tags on.
  final String? tag;

  /// Position in a ranked shelf (1, 2, 3 ...): drawn as a metallic corner tab ([RankBadge]).
  final int? rank;

  const AppTileCard({
    super.key,
    required this.name,
    required this.logo,
    this.subtitle = '',
    this.rating,
    this.onTap,
    this.heroTag,
    this.tag,
    this.rank,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cfg = ref.watch(appBoxProvider).valueOrNull ?? const AppBoxConfig();
    final shape = BorderRadius.circular(cfg.cardRadius);
    final scale = MediaQuery.textScalerOf(context);
    final centered = cfg.centered;
    // built-in look: a hairline edge so white cards stay defined on a light background
    final side = cfg.borderWidth > 0
        ? BorderSide(color: cfg.borderColor ?? Pal.soft, width: cfg.borderWidth)
        : (cfg.custom
            ? BorderSide.none
            : BorderSide(color: Pal.line.withOpacity(.6), width: .8));
    final gradient = cfg.cardColor2 != null
        ? LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [cfg.cardColor ?? Pal.surface, cfg.cardColor2!],
          )
        : (!cfg.custom
            // built-in look: a soft tint behind the icon fading into the card colour
            ? LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Pal.tint.withOpacity(Pal.dark ? .42 : .30), Pal.surface],
                stops: const [0, .62],
              )
            : null);
    final shadows = cfg.shadow == 'none'
        ? const <BoxShadow>[]
        : [
            BoxShadow(
              color: Colors.black.withOpacity(cfg.shadow == 'strong' ? 0.16 : 0.05),
              blurRadius: cfg.shadow == 'strong' ? 18 : 12,
              offset: Offset(0, cfg.shadow == 'strong' ? 6 : 4),
            ),
          ];
    final hasLine = cfg.showSubtitle || cfg.showRating;
    final alignBox = centered ? Alignment.center : Alignment.centerLeft;
    final lines = cfg.nameLines;
    final showTag = cfg.showTags && tag != null && tag!.isNotEmpty;

    Widget bottomLine() {
      if (cfg.showRating && rating != null && rating! > 0) {
        final r = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              rating!.toStringAsFixed(1),
              style: TextStyle(fontSize: 12, color: Pal.sub),
            ),
            const SizedBox(width: 2),
            Icon(Icons.star_rounded, size: 13, color: Pal.star),
          ],
        );
        if (cfg.ratingStyle != 'pill' && cfg.custom) return r;
        return DecoratedBox(
          decoration: BoxDecoration(
            color: Pal.star.withOpacity(0.16),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1), child: r),
        );
      }
      if (!cfg.showSubtitle || subtitle.isEmpty) return const SizedBox.shrink();
      if (cfg.custom) {
        return Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: centered ? TextAlign.center : TextAlign.start,
          style: TextStyle(fontSize: 12, color: Pal.mute),
        );
      }
      // built-in look: the line under the name is a small soft pill (size, category, reason)
      return DecoratedBox(
        decoration: BoxDecoration(
          color: Pal.soft,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
          child: Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11.5, color: Pal.sub, height: 1.15),
          ),
        ),
      );
    }

    return RepaintBoundary(
      child: Semantics(
      button: onTap != null,
      label: [
        if (rank != null) 'Rank $rank',
        name,
        if (subtitle.isNotEmpty) subtitle,
      ].join(', '),
      excludeSemantics: true,
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(borderRadius: shape, boxShadow: shadows),
        // Material + InkWell so the tile ripples (a bare GestureDetector gives no feedback).
        child: Material(
          color: gradient != null ? Colors.transparent : (cfg.cardColor ?? Pal.surface),
          shape: RoundedRectangleBorder(borderRadius: shape, side: side),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Ink(
              width: cfg.width,
              padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
              decoration: BoxDecoration(gradient: gradient),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: centered ? CrossAxisAlignment.center : CrossAxisAlignment.start,
                    children: [
                      Hero(
                        tag: heroTag ?? 'app-tile-$name',
                        child: Material(
                          color: Colors.transparent,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(cfg.logoRadiusPx),
                              boxShadow: cfg.shadow == 'none'
                                  ? const <BoxShadow>[]
                                  : [
                                      BoxShadow(
                                        color: Colors.black.withOpacity(.12),
                                        blurRadius: 9,
                                        offset: const Offset(0, 3),
                                      ),
                                    ],
                            ),
                            child: DecoratedBox(
                              // hairline ring: keeps white icons defined on the light card
                              position: DecorationPosition.foreground,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(cfg.logoRadiusPx),
                                border: Border.all(
                                    color: Colors.black.withOpacity(Pal.dark ? .0 : .07),
                                    width: .7),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(cfg.logoRadiusPx),
                                child: logo.startsWith('http')
                                    ? AppIcon(
                                        url: logo,
                                        size: cfg.logoSize,
                                        radius: cfg.logoRadiusPx,
                                        name: name)
                                    : AppMonogram(
                                        name: name,
                                        size: cfg.logoSize,
                                        radius: cfg.logoRadiusPx),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      // Fixed height, so one-line and two-line names leave the subtitle / rating
                      // on the same baseline across the whole grid row.
                      SizedBox(
                        height: scale.scale(lines * cfg.nameSize * 1.2 + 0.4),
                        width: double.infinity,
                        child: Align(
                          alignment: alignBox,
                          child: Text(
                            name,
                            maxLines: lines,
                            overflow: TextOverflow.ellipsis,
                            textAlign: centered ? TextAlign.center : TextAlign.start,
                            style: TextStyle(
                              fontSize: cfg.nameSize,
                              fontWeight: cfg.nameFontWeight,
                              color: cfg.nameColor ?? Pal.ink,
                              height: 1.2,
                            ),
                          ),
                        ),
                      ),
                      if (hasLine) ...[
                        const SizedBox(height: 6),
                        SizedBox(
                          height: scale.scale(16),
                          width: double.infinity,
                          child: Align(alignment: alignBox, child: bottomLine()),
                        ),
                      ],
                    ],
                  ),
                  // flush in the card's top-left corner (the card clips it), clear of the icon
                  if (!showTag && rank != null)
                    Positioned(
                      top: -12,
                      left: -10,
                      child: RankBadge(rank!),
                    ),
                  if (showTag)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          // white text on the tag: use the contrast-safe fill unless the admin picked a colour
                          color: cfg.tagColor ?? Pal.accentFill,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          child: Text(
                            tag!,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: .4,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }
}
