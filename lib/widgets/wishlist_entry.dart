import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/state/wishlist_providers.dart';
import '../theme/palette.dart';
import 'tappable.dart';

/// Round heart button that opens the wishlist, with the number of saved apps on it.
/// Watches only the saved list, so a heart tap elsewhere does not rebuild its parent.
class WishlistEntry extends ConsumerWidget {
  final VoidCallback onTap;
  const WishlistEntry({super.key, required this.onTap});

  static const heart = Color(0xFFE5486B);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = ref.watch(wishlistProvider.select((l) => l.length));
    return Tappable(
      radius: BorderRadius.circular(24),
      minSize: 48,
      label: n == 0 ? 'Wishlist, empty' : 'Wishlist, $n saved',
      onTap: onTap,
      child: Badge(
        isLabelVisible: n > 0,
        label: Text(n > 99 ? '99+' : '$n'),
        backgroundColor: heart,
        textColor: Colors.white,
        offset: const Offset(2, -2),
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: Pal.surface,
            shape: BoxShape.circle,
            border: Border.all(color: Pal.line),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(Pal.dark ? 0.10 : 0.05),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Icon(n > 0 ? Icons.favorite_rounded : Icons.favorite_border_rounded, color: heart, size: 24),
        ),
      ),
    );
  }
}
