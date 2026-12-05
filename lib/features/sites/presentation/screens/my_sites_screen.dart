import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/utils/providers.dart';
import '../../../../theme/palette.dart';
import '../../../../widgets/store_scaffold.dart';
import '../../../../widgets/ui_kit.dart';
import '../../data/site_model.dart';
import '../../data/site_repository.dart';
import '../../state/sites_providers.dart';
import '../widgets/site_widgets.dart';

/// The websites I shared: numbers, status (with the reason when suspended), edit and delete.
class MySitesScreen extends ConsumerWidget {
  const MySitesScreen({super.key});

  Future<void> _delete(BuildContext context, WidgetRef ref, SiteModel s) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Delete this website?'),
        content: Text('"${s.title}" will be removed from DarkStore. Its likes are lost too.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await SiteRepository.delete(s.id);
      ref.invalidate(mySitesProvider);
      ref.invalidate(sitesListProvider);
      messenger.showSnackBar(const SnackBar(content: Text('Website deleted.')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(SiteRepository.friendlyError(e))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final mine = ref.watch(mySitesProvider);
    final signedIn = user != null && !user.isAnonymous;

    Widget body;
    if (!signedIn) {
      body = DsEmptyState(
        icon: Icons.lock_outline_rounded,
        title: 'Sign in first',
        message: 'Sign in to see the websites you shared.',
        actionLabel: 'Go to Profile',
        onAction: () => context.go('/profile'),
      );
    } else {
      body = mine.when(
        loading: () => const Center(child: DsSpinner(label: 'Loading your websites')),
        error: (e, _) => DsEmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Could not load your websites',
          message: SiteRepository.friendlyError(e),
          actionLabel: 'Try again',
          onAction: () => ref.invalidate(mySitesProvider),
        ),
        data: (items) => items.isEmpty
            ? DsEmptyState(
                icon: Icons.public_rounded,
                title: 'You have not shared a website yet',
                message: 'Share your portfolio, tool or blog and let people preview and like it.',
                actionLabel: 'Share a website',
                actionIcon: Icons.add_rounded,
                onAction: () => context.push('/site-submit'),
              )
            : RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(mySitesProvider);
                  try {
                    await ref.read(mySitesProvider.future);
                  } catch (_) {}
                },
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(Sp.gutter, Sp.sm, Sp.gutter, Sp.xxxl),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: Sp.md),
                  itemBuilder: (_, i) => _MineCard(site: items[i], onDelete: () => _delete(context, ref, items[i])),
                ),
              ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: StoreBackground(
        child: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, Sp.lg, 0),
              child: Row(children: [
                IconButton(
                  tooltip: 'Back',
                  onPressed: () => context.canPop() ? context.pop() : context.go('/sites'),
                  icon: Icon(Icons.arrow_back_rounded, color: Pal.ink),
                ),
                Expanded(child: Semantics(header: true, child: Text('My websites', style: Ty.title))),
                if (signedIn)
                  FilledButton.tonalIcon(
                    onPressed: () => context.push('/site-submit'),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Share'),
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 38), visualDensity: VisualDensity.compact),
                  ),
              ]),
            ),
            Expanded(child: body),
          ]),
        ),
      ),
    );
  }
}

class _MineCard extends StatelessWidget {
  final SiteModel site;
  final VoidCallback onDelete;
  const _MineCard({required this.site, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    return DsCard(
      onTap: () => context.push('/site/${site.id}', extra: site),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          SizedBox(width: 72, child: SiteThumb(site: site, aspect: 4 / 3, radius: Rd.of(Rd.sm))),
          const SizedBox(width: Sp.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(site.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Ty.subtitle.copyWith(fontWeight: FontWeight.w800)),
              Text(site.host, maxLines: 1, overflow: TextOverflow.ellipsis, style: Ty.caption.copyWith(color: Pal.mute)),
              const SizedBox(height: Sp.xs),
              Wrap(spacing: Sp.xs + 2, runSpacing: 4, children: [
                if (site.isLive) DsPill('Live', tone: Pal.success) else DsPill('Suspended', tone: Pal.warning),
                DsPill('${compactNumber(site.likeCount)} likes', tone: const Color(0xFFE5486B), icon: Icons.favorite_rounded),
                DsPill('${compactNumber(site.viewCount)} views', tone: Pal.info),
              ]),
            ]),
          ),
        ]),
        if (!site.isLive) ...[
          const SizedBox(height: Sp.sm),
          Text(
            site.suspensionReason.isEmpty ? 'Hidden from other people by the DarkStore team.' : 'Hidden by the DarkStore team: ${site.suspensionReason}',
            style: Ty.small.copyWith(color: Pal.warning),
          ),
        ],
        const SizedBox(height: Sp.xs),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          TextButton.icon(
            onPressed: () => context.push('/site-submit', extra: site),
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text('Edit'),
          ),
          TextButton.icon(
            onPressed: onDelete,
            style: TextButton.styleFrom(foregroundColor: Pal.danger),
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
            label: const Text('Delete'),
          ),
        ]),
      ]),
    );
  }
}
