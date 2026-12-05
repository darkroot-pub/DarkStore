import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/utils/providers.dart';
import '../../../../theme/palette.dart';
import '../../../../widgets/store_scaffold.dart';
import '../../../../widgets/ui_kit.dart';
import '../../data/site_model.dart';
import '../../data/site_repository.dart';
import '../../state/sites_providers.dart';
import '../widgets/site_widgets.dart';

/// One website: picture, who shared it, Preview / Open, like, share, report.
class SiteDetailScreen extends ConsumerStatefulWidget {
  final String siteId;
  final SiteModel? initial;
  const SiteDetailScreen({super.key, required this.siteId, this.initial});
  @override
  ConsumerState<SiteDetailScreen> createState() => _SiteDetailScreenState();
}

class _SiteDetailScreenState extends ConsumerState<SiteDetailScreen> {
  @override
  void initState() {
    super.initState();
    // Counted once per time the page is opened.
    SiteRepository.countView(widget.siteId);
  }

  Future<void> _openInBrowser(SiteModel s) async {
    final u = Uri.tryParse(s.url);
    if (u == null) return;
    SiteRepository.countOpen(s.id);
    final ok = await launchUrl(u, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open the browser.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return SiteGate(id: widget.siteId, initial: widget.initial, builder: _page);
  }

  Widget _page(SiteModel site) {
    final me = ref.watch(currentUserProvider);
    final mine = me != null && me.uid == site.ownerUid;
    final likes = ref.watch(siteLikesProvider);
    final owner = ref.watch(userProfileProvider(site.ownerUid)).valueOrNull;
    final ownerName = (owner != null && owner.bestName.isNotEmpty) ? owner.bestName : 'a DarkStore member';

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: StoreBackground(
        child: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 0),
              child: Row(children: [
                IconButton(
                  tooltip: 'Back',
                  onPressed: () => context.canPop() ? context.pop() : context.go('/sites'),
                  icon: Icon(Icons.arrow_back_rounded, color: Pal.ink),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Share',
                  onPressed: () => Share.share('${site.title}\n${site.url}'),
                  icon: Icon(Icons.share_outlined, color: Pal.ink),
                ),
                if (!mine)
                  IconButton(
                    tooltip: 'Report',
                    onPressed: () => showReportSiteSheet(context, ref, site),
                    icon: Icon(Icons.flag_outlined, color: Pal.ink),
                  ),
              ]),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(Sp.gutter, 0, Sp.gutter, Sp.xxl),
                children: [
                  if (!site.isLive)
                    Padding(
                      padding: const EdgeInsets.only(bottom: Sp.md),
                      child: DsCard(
                        color: Pal.warning.withOpacity(.12),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Icon(Icons.visibility_off_rounded, color: Pal.warning),
                          const SizedBox(width: Sp.md),
                          Expanded(
                            child: Text(
                              site.suspensionReason.isEmpty
                                  ? 'This website is suspended and hidden from other people.'
                                  : 'Suspended and hidden from other people: ${site.suspensionReason}',
                              style: Ty.small,
                            ),
                          ),
                        ]),
                      ),
                    ),
                  SiteThumb(site: site, radius: Rd.card),
                  const SizedBox(height: Sp.lg),
                  Semantics(header: true, child: Text(site.title, style: Ty.headline)),
                  const SizedBox(height: Sp.xs),
                  Row(children: [
                    Icon(Icons.lock_outline_rounded, size: 14, color: Pal.sub),
                    const SizedBox(width: 5),
                    Flexible(child: Text(site.host, style: Ty.small.copyWith(color: Pal.sub), maxLines: 1, overflow: TextOverflow.ellipsis)),
                  ]),
                  const SizedBox(height: Sp.sm),
                  Wrap(spacing: Sp.sm, runSpacing: Sp.xs, children: [
                    DsPill(site.category, tone: Pal.accent, icon: Icons.category_outlined),
                    DsPill('${compactNumber(likes.countFor(site))} likes', tone: const Color(0xFFE5486B), icon: Icons.favorite_rounded),
                    DsPill('${compactNumber(site.viewCount)} views', tone: Pal.info, icon: Icons.visibility_outlined),
                  ]),
                  if (site.description.isNotEmpty) ...[
                    const SizedBox(height: Sp.lg),
                    Text(site.description, style: Ty.body.copyWith(height: 1.45)),
                  ],
                  const SizedBox(height: Sp.xs + 6),
                  Text('Shared by $ownerName', style: Ty.small.copyWith(color: Pal.mute)),
                  const SizedBox(height: Sp.xl),
                  if (site.isLive) ...[
                    FilledButton.icon(
                      onPressed: () => context.push('/site/${site.id}/preview', extra: site),
                      icon: const Icon(Icons.visibility_rounded),
                      label: const Text('Preview here'),
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48), shape: RoundedRectangleBorder(borderRadius: Rd.field)),
                    ),
                    const SizedBox(height: Sp.sm),
                    Row(children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _openInBrowser(site),
                          icon: const Icon(Icons.open_in_new_rounded, size: 18),
                          label: const Text('Open in browser'),
                          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46), shape: RoundedRectangleBorder(borderRadius: Rd.field)),
                        ),
                      ),
                      const SizedBox(width: Sp.sm),
                      DecoratedBox(
                        decoration: BoxDecoration(border: Border.all(color: Pal.line), borderRadius: Rd.field),
                        child: SiteLikeButton(site: site, large: true),
                      ),
                    ]),
                  ],
                  if (mine) ...[
                    const SizedBox(height: Sp.sm),
                    TextButton.icon(
                      onPressed: () => context.push('/site-submit', extra: site),
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('Edit my website'),
                    ),
                  ],
                  const SizedBox(height: Sp.xl),
                  DsCard(
                    color: Pal.field,
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Icon(Icons.shield_outlined, size: 20, color: Pal.sub),
                      const SizedBox(width: Sp.md),
                      Expanded(
                        child: Text(
                          'DarkStore only links to this website. It is run by someone else, so never enter passwords or payment details unless you trust it. '
                          'If something looks wrong, use Report.',
                          style: Ty.small.copyWith(color: Pal.sub, height: 1.4),
                        ),
                      ),
                    ]),
                  ),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
