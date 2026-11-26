import 'package:flutter/material.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../core/utils/safe_back.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/utils/providers.dart';
import '../../../../widgets/error_view.dart';
import '../../../../widgets/store_scaffold.dart';
import '../widgets/collection_strip.dart';
import '../../../../theme/palette.dart';

/// Apps inside one collection.
class CollectionScreen extends ConsumerWidget {
  final String collectionId;
  const CollectionScreen({super.key, required this.collectionId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(languageProvider);
    final cols = ref.watch(collectionsProvider);
    final apps = ref.watch(appsProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: StoreBackground(
        child: SafeArea(
          child: cols.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ErrorView.from(e, onRetry: () => ref.invalidate(collectionsProvider)),
            data: (list) {
              final matches = list.where((c) => c.id == collectionId);
              if (matches.isEmpty) {
                return EmptyView(
                  message: L10n.get('col_empty', lang),
                  icon: Icons.collections_bookmark_outlined,
                );
              }
              final c = matches.first;
              final color = parseCollectionColor(c.color);
              final all = apps.valueOrNull ?? const [];
              final byId = {for (final a in all) a.id: a};
              final items = [
                for (final id in c.appIds)
                  if (byId[id] != null) byId[id]!,
              ];
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip:
                            MaterialLocalizations.of(context).backButtonTooltip,
                        onPressed: () => context.safeBack(),
                        icon: const Icon(Icons.arrow_back_ios_new, size: 20),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      gradient: LinearGradient(
                          colors: [color, color.withOpacity(0.7)]),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(c.titleFor(lang),
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.w800)),
                        if (c.subtitleFor(lang).isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(c.subtitleFor(lang),
                              style: const TextStyle(color: Colors.white70)),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (items.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Center(child: Text(L10n.get('col_empty', lang))),
                    )
                  else
                    for (final a in items)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Material(
                          color: Pal.surface,
                          borderRadius: BorderRadius.circular(16),
                          child: ListTile(
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16)),
                            leading: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: a.logo.startsWith('http')
                                  ? AppIcon(url: a.logo, size: 48, radius: 10)
                                  : const SizedBox(width: 48, height: 48),
                            ),
                            title: Text(a.name,
                                maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(a.category.isNotEmpty
                                ? a.category
                                : a.developer),
                            trailing: Text(L10n.get('col_view', lang),
                                style: TextStyle(
                                    color: Pal.accentText,
                                    fontWeight: FontWeight.w700)),
                            onTap: () => context.push('/app/${a.id}'),
                          ),
                        ),
                      ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
