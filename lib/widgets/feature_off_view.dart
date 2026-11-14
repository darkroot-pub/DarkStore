import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/l10n/l10n.dart';
import '../theme/palette.dart';

/// Shown in place of a feature the admin has switched off (admin panel -> Features).
class FeatureOffView extends ConsumerWidget {
  final String message;
  final IconData icon;
  const FeatureOffView({super.key, this.message = '', this.icon = Icons.pause_circle_outline_rounded});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = message.trim().isEmpty ? ref.tr('feat_off_m') : message.trim();
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: Pal.mute),
            const SizedBox(height: 16),
            Text(ref.tr('feat_off_t'),
                textAlign: TextAlign.center,
                style: TextStyle(color: Pal.ink, fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(text,
                textAlign: TextAlign.center,
                style: TextStyle(color: Pal.sub, fontSize: 15, height: 1.35)),
          ],
        ),
      ),
    );
  }
}
