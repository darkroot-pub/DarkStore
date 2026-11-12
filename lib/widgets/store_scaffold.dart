import 'package:flutter/rendering.dart' show FloatingHeaderSnapConfiguration;
import 'package:cached_network_image/cached_network_image.dart';
import 'app_icon.dart';
import '../core/services/voice_search_service.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/l10n/l10n.dart';
import '../core/state/premium_providers.dart';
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
class SliverFloatingBox extends StatelessWidget {
  final Widget child;
  final double extent;
  const SliverFloatingBox({super.key, required this.child, required this.extent});

  @override
  Widget build(BuildContext context) {
    return SliverPersistentHeader(
      floating: true,
      delegate: _FloatingBoxDelegate(child, extent),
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
  _FloatingBoxDelegate(this.child, this.extent);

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
    return ClipRect(
      child: t == 0 ? full : Opacity(opacity: 1 - t, child: full),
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

/// Horizontal app tile matching screenshot cards.
class AppTileCard extends StatelessWidget {
  final String name;
  final String logo;
  final String subtitle;
  final double? rating;
  final VoidCallback? onTap;
  final String? heroTag;

  const AppTileCard({
    super.key,
    required this.name,
    required this.logo,
    this.subtitle = '',
    this.rating,
    this.onTap,
    this.heroTag,
  });

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(20);
    return Semantics(
      button: onTap != null,
      label: subtitle.isEmpty ? name : '$name, $subtitle',
      excludeSemantics: true,
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: shape,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        // Material + InkWell so the tile ripples (a bare GestureDetector gives no feedback).
        child: Material(
          color: Pal.surface,
          borderRadius: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              width: 112,
              padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Hero(
              tag: heroTag ?? 'app-tile-$name',
              child: Material(
                color: Colors.transparent,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: logo.startsWith('http')
                      ? AppIcon(url: logo, size: 62, radius: 16)
                      : _ph(),
                ),
              ),
            ),
            const SizedBox(height: 8),
            // Always two lines tall, so one-line and two-line names leave the
            // subtitle / rating on the same baseline across the whole grid row.
            SizedBox(
              height: MediaQuery.textScalerOf(context).scale(29),
              width: double.infinity,
              child: Center(
                child: Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Pal.ink,
                    height: 1.2,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: MediaQuery.textScalerOf(context).scale(16),
              width: double.infinity,
              child: Center(
                child: rating != null && rating! > 0
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            rating!.toStringAsFixed(1),
                            style: TextStyle(fontSize: 11, color: Pal.sub),
                          ),
                          const SizedBox(width: 2),
                          const Icon(Icons.star_rounded,
                              size: 13, color: Color(0xFFFFB800)),
                        ],
                      )
                    : Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, color: Pal.mute),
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

  Widget _ph() => Container(
        width: 62,
        height: 62,
        color: Pal.soft,
        child: Icon(Icons.android, color: Pal.mute),
      );
}
