import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/state/updates_providers.dart';
import '../data/models/app_model.dart';
import '../features/orion/presentation/widgets/orion_motion.dart'
    show Reveal, SpringTap;
import '../theme/palette.dart';
import 'app_icon.dart';
import 'category_shelves.dart' show ShelfData, showShelfSheet;

/// "N updates ready" for every source (DarkStore, Orion, F-Droid) in one card.
/// Tap opens the list; each row opens the app page where Update is.
class UpdatesDeck extends ConsumerWidget {
  const UpdatesDeck({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final apps = ref.watch(allUpdatesProvider.select((v) => v.valueOrNull));
    if (apps == null || apps.isEmpty) return const SizedBox.shrink();
    return Reveal(
      id: 'home-updates-deck',
      child: _Deck(
        apps: apps,
        onTap: () => showShelfSheet(
          context,
          ShelfData('updates', 'Updates ready', const [], apps,
              subtitle: 'Tap an app, then Update'),
        ),
      ),
    );
  }
}

class _Deck extends StatelessWidget {
  final List<AppModel> apps;
  final VoidCallback onTap;
  const _Deck({required this.apps, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final n = apps.length;
    final shown = apps.take(3).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: SpringTap(
        radius: BorderRadius.circular(28),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
              color: Pal.surface, borderRadius: BorderRadius.circular(28)),
          child: Row(children: [
            SizedBox(
              width: 40.0 + (shown.length - 1) * 22,
              height: 40,
              child: Stack(children: [
                for (var i = 0; i < shown.length; i++)
                  Positioned(
                      left: i * 22.0,
                      child: AppIcon(
                          url: shown[i].logo,
                          size: 40,
                          radius: 10,
                          name: shown[i].name)),
              ]),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(n == 1 ? '1 update ready' : '$n updates ready',
                    style: TextStyle(
                        color: Pal.ink, fontSize: 15, fontWeight: FontWeight.w800)),
                Text(
                    apps.take(2).map((a) => a.name).join(', ') +
                        (n > 2 ? ' +${n - 2}' : ''),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Pal.sub, fontSize: 12.5)),
              ]),
            ),
            Icon(Icons.chevron_right_rounded, color: Pal.sub),
          ]),
        ),
      ),
    );
  }
}
