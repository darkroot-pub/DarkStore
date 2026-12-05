import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/utils/providers.dart';
import '../../../../theme/palette.dart';
import '../../../../widgets/ui_kit.dart';
import '../../data/site_model.dart';
import '../../data/site_repository.dart';
import '../../state/sites_providers.dart';

/// Big number -> "1.2K" (whole numbers below 1 000).
String compactNumber(int n) {
  if (n < 1000) return '$n';
  if (n < 1000000) {
    final v = n / 1000;
    return '${v >= 100 || v == v.roundToDouble() ? v.round() : v.toStringAsFixed(1)}K';
  }
  final v = n / 1000000;
  return '${v >= 100 || v == v.roundToDouble() ? v.round() : v.toStringAsFixed(1)}M';
}

/// The picture of a website: the owner's thumbnail, or a calm coloured tile with the first letter.
class SiteThumb extends StatelessWidget {
  final SiteModel site;
  final double aspect;
  final BorderRadius radius;
  const SiteThumb({super.key, required this.site, this.aspect = 16 / 9, this.radius = BorderRadius.zero});

  @override
  Widget build(BuildContext context) {
    final hue = (site.host.codeUnits.fold<int>(7, (a, b) => (a * 31 + b) & 0xFFFF) % 360).toDouble();
    final base = HSLColor.fromAHSL(1, hue, .42, Pal.dark ? .26 : .52).toColor();
    final alt = HSLColor.fromAHSL(1, (hue + 40) % 360, .45, Pal.dark ? .18 : .42).toColor();
    final letter = (site.title.isEmpty ? site.host : site.title).trim();
    final tile = Container(
      decoration: BoxDecoration(gradient: LinearGradient(colors: [base, alt], begin: Alignment.topLeft, end: Alignment.bottomRight)),
      alignment: Alignment.center,
      child: Text(
        letter.isEmpty ? '?' : String.fromCharCode(letter.runes.first).toUpperCase(),
        style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w800),
      ),
    );
    return ClipRRect(
      borderRadius: radius,
      child: AspectRatio(
        aspectRatio: aspect,
        child: site.thumbnail.isEmpty
            ? tile
            : CachedNetworkImage(
                imageUrl: site.thumbnail,
                fit: BoxFit.cover,
                fadeInDuration: const Duration(milliseconds: 150),
                placeholder: (_, __) => tile,
                errorWidget: (_, __, ___) => tile,
              ),
      ),
    );
  }
}

/// Heart + number. Works for a signed-in person; otherwise explains why nothing happened.
class SiteLikeButton extends ConsumerWidget {
  final SiteModel site;
  final bool large;
  const SiteLikeButton({super.key, required this.site, this.large = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final likes = ref.watch(siteLikesProvider);
    final liked = likes.liked.contains(site.id);
    final count = likes.countFor(site);
    final color = liked ? const Color(0xFFE5486B) : Pal.sub;
    final size = large ? 22.0 : 18.0;
    return Semantics(
      button: true,
      selected: liked,
      label: liked ? 'Unlike, $count likes' : 'Like, $count likes',
      child: InkWell(
        borderRadius: Rd.chip,
        onTap: () async {
          final user = ref.read(currentUserProvider);
          final messenger = ScaffoldMessenger.of(context);
          if (user == null || user.isAnonymous) {
            messenger.showSnackBar(const SnackBar(content: Text('Please sign in to like websites.')));
            return;
          }
          final err = await ref.read(siteLikesProvider.notifier).toggle(site.id);
          if (err != null) messenger.showSnackBar(SnackBar(content: Text(err)));
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(liked ? Icons.favorite_rounded : Icons.favorite_border_rounded, size: size, color: color),
              const SizedBox(width: 5),
              Text(compactNumber(count), style: TextStyle(color: color, fontSize: large ? 15 : 13, fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// One website in a list.
class SiteCard extends StatelessWidget {
  final SiteModel site;
  const SiteCard({super.key, required this.site});

  @override
  Widget build(BuildContext context) {
    return DsCard(
      padding: EdgeInsets.zero,
      onTap: () => context.push('/site/${site.id}', extra: site),
      semanticLabel: '${site.title}, ${site.host}',
      child: ExcludeSemantics(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SiteThumb(site: site, radius: const BorderRadius.vertical(top: Radius.circular(Rd.lg))),
          Padding(
            padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.md, Sp.sm, Sp.xs),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(site.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Ty.subtitle.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Row(children: [
                Icon(Icons.lock_outline_rounded, size: 12, color: Pal.mute),
                const SizedBox(width: 4),
                Flexible(child: Text(site.host, maxLines: 1, overflow: TextOverflow.ellipsis, style: Ty.caption.copyWith(color: Pal.mute))),
              ]),
              if (site.description.isNotEmpty) ...[
                const SizedBox(height: Sp.xs + 2),
                Text(site.description, maxLines: 2, overflow: TextOverflow.ellipsis, style: Ty.small.copyWith(color: Pal.sub)),
              ],
              const SizedBox(height: Sp.xs),
              Row(children: [
                DsPill(site.category, tone: Pal.accent),
                const Spacer(),
                SiteLikeButton(site: site),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Reasons offered when reporting a website.
const _reportReasons = <String>[
  'Looks like a scam or phishing',
  'Harmful or contains malware',
  'Adult or violent content',
  'Not what it claims to be',
  'Something else',
];

Future<void> showReportSiteSheet(BuildContext context, WidgetRef ref, SiteModel site) async {
  final user = ref.read(currentUserProvider);
  final messenger = ScaffoldMessenger.of(context);
  if (user == null || user.isAnonymous) {
    messenger.showSnackBar(const SnackBar(content: Text('Please sign in to report a website.')));
    return;
  }
  final reason = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    backgroundColor: Pal.surface,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Sp.xl, 0, Sp.xl, Sp.xs),
          child: Text('Report this website', style: Ty.title),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(Sp.xl, 0, Sp.xl, Sp.sm),
          child: Text('Several reports hide a website until the DarkStore team checks it.', style: Ty.small.copyWith(color: Pal.sub)),
        ),
        for (final r in _reportReasons)
          ListTile(
            title: Text(r, style: Ty.body),
            leading: Icon(Icons.flag_outlined, color: Pal.danger),
            onTap: () => Navigator.pop(ctx, r),
          ),
        const SizedBox(height: Sp.sm),
      ]),
    ),
  );
  if (reason == null) return;
  try {
    await SiteRepository.report(site.id, user.uid, reason);
    messenger.showSnackBar(const SnackBar(content: Text('Thanks. We will check this website.')));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(SiteRepository.friendlyError(e))));
  }
}

/// Shows [builder] with the website; loads it by id when only the id is known (deep link, notification).
class SiteGate extends ConsumerWidget {
  final String id;
  final SiteModel? initial;
  final Widget Function(SiteModel site) builder;
  const SiteGate({super.key, required this.id, required this.initial, required this.builder});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (initial != null) return builder(initial!);
    final async = ref.watch(siteByIdProvider(id));
    return async.when(
      loading: () => const Scaffold(body: Center(child: DsSpinner(label: 'Loading website'))),
      error: (_, __) => Scaffold(
        appBar: AppBar(),
        body: DsEmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Could not load this website',
          message: 'Please check your internet connection and try again.',
          actionLabel: 'Try again',
          onAction: () => ref.invalidate(siteByIdProvider(id)),
        ),
      ),
      data: (s) => s == null
          ? Scaffold(
              appBar: AppBar(),
              body: const DsEmptyState(
                icon: Icons.public_off_rounded,
                title: 'Website not available',
                message: 'It may have been removed or suspended.',
              ),
            )
          : builder(s),
    );
  }
}
