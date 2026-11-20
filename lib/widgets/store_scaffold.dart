import 'package:flutter/rendering.dart' show FloatingHeaderSnapConfiguration;
import 'package:cached_network_image/cached_network_image.dart';
import 'app_icon.dart';
import '../core/services/voice_search_service.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/l10n/l10n.dart';
import '../core/state/announce_provider.dart';
import '../core/state/premium_providers.dart';
import '../data/models/app_box_config.dart';
import '../core/utils/providers.dart';
import '../theme/app_theme.dart';
import '../theme/palette.dart';
import 'tappable.dart';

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
      padding: const EdgeInsets.fromLTRB(16, 6, 12, 4),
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
                          color: Pal.accent,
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
                    fontSize: 11,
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
            child: _circleBtn(Icons.notifications_none_rounded, onNotifications),
          ),
          const SizedBox(width: 8),
          _circleBtn(Icons.settings_outlined, onSettings),
          const SizedBox(width: 8),
          Tappable(
            radius: BorderRadius.circular(20), label: 'Profile',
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

  Widget _circleBtn(IconData icon, VoidCallback? onTap) {
    return Tappable(
      radius: BorderRadius.circular(20),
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
  const StoreSearchBar({
    super.key,
    this.onTap,
    this.hint = 'Search apps & games…',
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Tappable(
      radius: BorderRadius.circular(28), label: 'Search apps',
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.only(left: 16, right: 4),
        height: 48,
        decoration: BoxDecoration(
          color: Pal.surface,
          borderRadius: BorderRadius.circular(28),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Icon(Icons.search, color: Colors.grey.shade400, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                hint,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.grey.shade400,
                  fontSize: 15,
                ),
              ),
            ),
            IconButton(
              tooltip: L10n.get('voice_prompt', ref.read(languageProvider)),
              onPressed: () => _voice(context, ref),
              icon: Icon(Icons.mic_none_rounded,
                  color: Colors.grey.shade500, size: 24),
            ),
          ],
        ),
      ),
    ));
  }
}

class SectionTitle extends StatelessWidget {
  final String title;
  final VoidCallback? onMore;
  const SectionTitle(this.title, {super.key, this.onMore});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: Pal.ink,
              ),
            ),
          ),
          if (onMore != null)
            Tappable(
              radius: BorderRadius.circular(8), minSize: 48,
              onTap: onMore,
              child: Text(
                tr('more_arrow'),
                style: TextStyle(
                  color: Pal.accent,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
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

  const AppTileCard({
    super.key,
    required this.name,
    required this.logo,
    this.subtitle = '',
    this.rating,
    this.onTap,
    this.heroTag,
    this.tag,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cfg = ref.watch(appBoxProvider).valueOrNull ?? const AppBoxConfig();
    final shape = BorderRadius.circular(cfg.cardRadius);
    final scale = MediaQuery.textScalerOf(context);
    final centered = cfg.centered;
    final side = cfg.borderWidth > 0
        ? BorderSide(color: cfg.borderColor ?? Pal.soft, width: cfg.borderWidth)
        : BorderSide.none;
    final gradient = cfg.cardColor2 != null
        ? LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [cfg.cardColor ?? Pal.surface, cfg.cardColor2!],
          )
        : null;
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
              style: TextStyle(fontSize: 11, color: Pal.sub),
            ),
            const SizedBox(width: 2),
            const Icon(Icons.star_rounded, size: 13, color: Color(0xFFFFB800)),
          ],
        );
        if (cfg.ratingStyle != 'pill') return r;
        return DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xFFFFB800).withOpacity(0.16),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1), child: r),
        );
      }
      if (!cfg.showSubtitle) return const SizedBox.shrink();
      return Text(
        subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: centered ? TextAlign.center : TextAlign.start,
        style: TextStyle(fontSize: 11, color: Pal.mute),
      );
    }

    return Semantics(
      button: onTap != null,
      label: subtitle.isEmpty ? name : '$name, $subtitle',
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
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(cfg.logoRadiusPx),
                            child: logo.startsWith('http')
                                ? AppIcon(url: logo, size: cfg.logoSize, radius: cfg.logoRadiusPx)
                                : _ph(cfg.logoSize),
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
                  if (showTag)
                    Positioned(
                      top: -12,
                      left: -10,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: cfg.tagColor ?? Pal.accent,
                          borderRadius: const BorderRadius.only(
                            topLeft: Radius.circular(4),
                            bottomRight: Radius.circular(10),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          child: Text(
                            tag!,
                            style: const TextStyle(
                              fontSize: 9,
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
    );
  }

  Widget _ph(double size) => Container(
        width: size,
        height: size,
        color: Pal.soft,
        child: Icon(Icons.android, color: Pal.mute),
      );
}
