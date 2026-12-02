import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/state/perf_settings.dart';
import '../core/state/premium_providers.dart';
import '../core/state/wishlist_providers.dart';
import '../theme/palette.dart';

/// Heart that saves an app for later. Free: up to [kFreeWishlistLimit] apps,
/// Premium: unlimited.
class WishlistButton extends ConsumerWidget {
  final String appId;
  final double size;
  const WishlistButton(this.appId, {super.key, this.size = 22});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(wishlistProvider.select((l) => l.contains(appId)));
    return InkResponse(
      radius: 22,
      onTap: () => toggleWishlist(context, ref, appId),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
        child: Icon(
          saved ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          key: ValueKey(saved),
          size: size,
          color: saved ? const Color(0xFFE5486B) : Pal.mute,
        ),
      ),
    );
  }
}

/// Saves / removes an app with the same feedback everywhere (rows, shelves, the details page).
Future<void> toggleWishlist(BuildContext context, WidgetRef ref, String appId) async {
  PerfSettings.tick();
  final premium = ref.read(isPremiumProvider);
  final r = await ref.read(wishlistProvider.notifier).toggle(appId, premium: premium);
  if (!context.mounted) return;
  final m = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
  switch (r) {
    case WishlistResult.added:
      m.showSnackBar(SnackBar(
          content: const Text('Saved for later'),
          duration: const Duration(seconds: 2),
          action: SnackBarAction(label: 'View', onPressed: () => context.push('/wishlist'))));
    case WishlistResult.removed:
      break;
    case WishlistResult.limitReached:
      m.showSnackBar(SnackBar(
        content: Text('Free members can save $kFreeWishlistLimit apps. Premium saves unlimited.'),
        action: SnackBarAction(label: 'Premium', onPressed: () => context.push('/referral')),
      ));
  }
}
