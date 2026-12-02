import '../../../../widgets/app_icon.dart';
import '../../../../widgets/net_image.dart';
import '../../../../widgets/html_text.dart';
import '../../../../widgets/link_text.dart' show LinkText;
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/utils/providers.dart';
import '../../../../data/models/app_model.dart';
import '../../../../data/models/review_model.dart';
import '../../../chat/presentation/widgets/chat_avatar.dart';
import '../../../../theme/palette.dart';
import '../../../../widgets/tappable.dart';


/// Red notice shown when an app has been suspended by the admins.
class SuspendedBanner extends StatelessWidget {
  final AppModel app;
  const SuspendedBanner({super.key, required this.app});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFEE2E2),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.block, color: Colors.red),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              app.suspensionReason.isNotEmpty
                  ? 'This app is suspended: ${app.suspensionReason}'
                  : 'This app is suspended and cannot be downloaded.',
              style: const TextStyle(color: Color(0xFF7F1D1D)),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Verified by Dark Store" strip plus size / ads facts.
class AppFactsCard extends ConsumerWidget {
  final AppModel app;
  const AppFactsCard({super.key, required this.app});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(languageProvider);
    Widget fact(String label, String value) => Expanded(
          child: Column(
            children: [
              Text(value,
                  style: TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 15, color: Pal.ink)),
              const SizedBox(height: 2),
              Text(label,
                  style: TextStyle(fontSize: 11, color: Pal.sub)),
            ],
          ),
        );

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Pal.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          if (app.isApproved && !app.isOrion && !app.isFdroid)
            Row(
              children: [
                Icon(Icons.verified, color: Pal.accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(L10n.get('det_verified', lang),
                          style: TextStyle(
                              fontWeight: FontWeight.w700, color: Pal.ink)),
                      Text(L10n.get('det_verified_sub', lang),
                          style:
                              TextStyle(fontSize: 12, color: Pal.sub)),
                    ],
                  ),
                ),
              ],
            ),
          if (app.isOrion || app.isFdroid)
            Row(
              children: [
                Icon(Icons.public_rounded, color: Pal.accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          app.isOrion
                              ? 'Open-source catalogue'
                              : 'F-Droid catalogue',
                          style: TextStyle(
                              fontWeight: FontWeight.w700, color: Pal.ink)),
                      Text(
                          app.isOrion
                              ? 'Public builds from the open-source index'
                              : 'Listed on F-Droid / IzzyOnDroid',
                          style:
                              TextStyle(fontSize: 12, color: Pal.sub)),
                    ],
                  ),
                ),
              ],
            ),
          if (app.isApproved || app.isOrion || app.isFdroid)
            const Divider(height: 22),
          Row(
            children: [
              fact(L10n.get('det_size', lang),
                  app.sizeLabel.isEmpty ? '—' : app.sizeLabel),
              fact('Version', app.version.isEmpty ? '—' : app.version),
              // The app's own flag, for everybody. (Premium only removes ads inside DarkStore itself; it says
              // nothing about the ads an app brings along, so it must not turn "Contains ads" into "None".)
              fact(L10n.get('det_ads', lang),
                  app.hasAds ? L10n.get('det_ads_yes', lang) : L10n.get('det_ads_no', lang)),
            ],
          ),
        ],
      ),
    );
  }
}

/// Expandable description.
class ExpandableText extends StatefulWidget {
  final String title;
  final String text;
  final String lessLabel;
  final String moreLabel;
  const ExpandableText({
    super.key,
    required this.title,
    required this.text,
    required this.lessLabel,
    required this.moreLabel,
  });

  @override
  State<ExpandableText> createState() => _ExpandableTextState();
}

class _ExpandableTextState extends State<ExpandableText> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    if (widget.text.trim().isEmpty) return const SizedBox.shrink();
    final long = stripHtml(widget.text).length > 180;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.title,
              style: TextStyle(
                  fontSize: 17, fontWeight: FontWeight.w700, color: Pal.ink)),
          const SizedBox(height: 8),
          HtmlText(
            widget.text,
            maxLines: _open || !long ? null : 4,
            overflow: _open || !long ? TextOverflow.visible : TextOverflow.fade,
            style: TextStyle(color: Pal.sub, fontSize: 14, height: 1.45),
          ),
          if (long)
            TextButton(
              onPressed: () => setState(() => _open = !_open),
              child: Text(_open ? widget.lessLabel : widget.moreLabel),
            ),
        ],
      ),
    );
  }
}

/// One past release from `versionHistoryJson`.
class VersionEntry {
  final String version;
  final String changelog;
  final int date;
  const VersionEntry(this.version, this.changelog, this.date);
}

/// Tolerant parser: accepts a JSON array of objects (version / versionName,
/// changelog / notes / changes, date / timestamp) in any order.
List<VersionEntry> parseVersionHistory(String raw) {
  if (raw.trim().isEmpty) return const [];
  try {
    final decoded = jsonDecode(raw);
    final items = decoded is List
        ? decoded
        : (decoded is Map ? decoded.values.toList() : const []);
    final out = <VersionEntry>[];
    for (final it in items) {
      if (it is! Map) continue;
      String s(List<String> keys) {
        for (final k in keys) {
          final v = it[k];
          if (v != null && '$v'.trim().isNotEmpty) return '$v';
        }
        return '';
      }

      final d = s(['date', 'timestamp', 'time', 'createdAt']);
      out.add(VersionEntry(
        s(['version', 'versionName', 'name']),
        s(['changelog', 'notes', 'changes', 'whatsNew']),
        int.tryParse(d) ?? 0,
      ));
    }
    out.sort((a, b) => b.date.compareTo(a.date));
    return out;
  } catch (_) {
    return const [];
  }
}

/// What's new (current changelog) + older versions.
class WhatsNewSection extends ConsumerWidget {
  final AppModel app;
  const WhatsNewSection({super.key, required this.app});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(languageProvider);
    final history = parseVersionHistory(app.versionHistoryJson);
    if (app.changelog.trim().isEmpty && history.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(L10n.get('det_whatsnew', lang),
              style: TextStyle(
                  fontSize: 17, fontWeight: FontWeight.w700, color: Pal.ink)),
          const SizedBox(height: 6),
          if (app.changelog.trim().isNotEmpty)
            LinkText('v${app.version}\n${app.changelog}',
                style: TextStyle(color: Pal.sub, height: 1.4),
                linkColor: Pal.accent),
          if (history.isNotEmpty)
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(tr('det_vhist'),
                    style: TextStyle(fontWeight: FontWeight.w600)),
                children: [
                  for (final v in history)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(v.version.isEmpty ? '—' : 'v${v.version}'),
                      subtitle: v.changelog.isEmpty
                          ? null
                          : LinkText(v.changelog,
                              style: TextStyle(color: Pal.sub, fontSize: 13),
                              linkColor: Pal.accent),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Developer row: avatar, name, follow button, opens the developer page.
class DeveloperCard extends ConsumerWidget {
  final AppModel app;
  final double inset;
  const DeveloperCard({super.key, required this.app, this.inset = 16});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dev = ref.watch(developerByUidProvider(app.ownerUid)).valueOrNull;
    final me = ref.watch(currentUserProvider);
    final name = dev?.bestName ?? app.developer;
    final isMe = dev != null && me?.uid == dev.uid;
    final moreCount = (app.isFdroid || app.isOrion)
        ? ref
            .watch(fdroidSameDeveloperProvider((id: app.id, dev: app.developer)))
            .length
        : 0;
    final following = dev == null
        ? false
        : (ref.watch(isFollowingProvider(dev.uid)).valueOrNull ?? false);

    return Container(
      margin: EdgeInsets.fromLTRB(inset, 18, inset, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Pal.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: dev == null ? null : () => context.push('/developer/${dev.uid}'),
            child: ChatAvatar(
                url: dev?.profilePhotoUrl ?? '', name: name, radius: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Tappable(
              radius: BorderRadius.circular(8),
              onTap: dev == null
                  ? null
                  : () => context.push('/developer/${dev.uid}'),
              child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontWeight: FontWeight.w700, color: Pal.ink)),
                if (dev != null)
                  DeveloperIdChip(uid: dev.uid)
                else
                  Text(
                      moreCount > 0
                          ? L10n.format(tr('dev_apps'), [moreCount + 1])
                          : tr('developer'),
                      style: TextStyle(fontSize: 12, color: Pal.sub)),
              ],
            ),
            ),
          ),
          if (dev != null && !isMe && me != null && !me.isAnonymous)
            following
                ? OutlinedButton(
                    onPressed: () => ref
                        .read(extraDatasourceProvider)
                        .setFollowing(me.uid, dev.uid, false),
                    child: Text(tr('following')),
                  )
                : FilledButton(
                    style: FilledButton.styleFrom(
                        backgroundColor: Pal.accentFill),
                    onPressed: () => ref
                        .read(extraDatasourceProvider)
                        .setFollowing(me.uid, dev.uid, true),
                    child: Text(tr('follow')),
                  ),
        ],
      ),
    );
  }
}

/// Other apps by the same developer.
class MoreFromDeveloper extends ConsumerWidget {
  final AppModel app;
  final double inset;
  const MoreFromDeveloper({super.key, required this.app, this.inset = 16});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Open-source apps: same developer inside the F-Droid / IzzyOnDroid
    // catalogue. DarkStore apps: same publisher account.
    final List<AppModel> others;
    if ((app.isFdroid || app.isOrion)) {
      others = ref
          .watch(fdroidSameDeveloperProvider((id: app.id, dev: app.developer)));
    } else {
      final all = ref.watch(appsProvider).valueOrNull ?? const <AppModel>[];
      others = all
          .where((a) =>
              a.id != app.id &&
              ((app.submittedBy.isNotEmpty &&
                      a.submittedBy.toLowerCase() ==
                          app.submittedBy.toLowerCase()) ||
                  (app.submittedBy.isEmpty &&
                      a.developer.isNotEmpty &&
                      a.developer == app.developer)))
          .toList();
    }
    if (others.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(inset, 20, inset, 8),
          child: Text(
              L10n.format(tr('more_from'), [
                ref.watch(appDeveloperNameProvider(
                    (uid: app.ownerUid, fallback: app.developer)))
              ]),
              style: TextStyle(
                  fontSize: 17, fontWeight: FontWeight.w700, color: Pal.ink)),
        ),
        SizedBox(
          height: 112,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: inset),
            itemCount: others.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) {
              final a = others[i];
              return InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => context.push('/app/${a.id}'),
                child: SizedBox(
                  width: 78,
                  child: Column(
                    children: [
                      AppIcon(url: a.logo, size: 64, radius: 16),
                      const SizedBox(height: 6),
                      Text(a.name,
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11)),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// 5-to-1 star histogram built from the loaded reviews.
class RatingHistogram extends StatelessWidget {
  final List<ReviewModel> reviews;
  final double average;
  final double inset;
  const RatingHistogram(
      {super.key, required this.reviews, required this.average, this.inset = 16});

  @override
  Widget build(BuildContext context) {
    if (reviews.isEmpty) return const SizedBox.shrink();
    final counts = List<int>.filled(6, 0);
    for (final r in reviews) {
      final s = r.stars.clamp(1, 5);
      counts[s]++;
    }
    final total = reviews.length;
    final avg = average > 0
        ? average
        : reviews.fold<int>(0, (a, r) => a + r.stars) / total;
    return Container(
      margin: EdgeInsets.fromLTRB(inset, 12, inset, 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Pal.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Column(
            children: [
              Text(avg.toStringAsFixed(1),
                  style: TextStyle(
                      fontSize: 34, fontWeight: FontWeight.w800, color: Pal.ink)),
              Text('$total',
                  style: TextStyle(fontSize: 12, color: Pal.sub)),
            ],
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              children: [
                for (var s = 5; s >= 1; s--)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Text('$s',
                            style: TextStyle(fontSize: 11, color: Pal.sub)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: counts[s] / total,
                              minHeight: 6,
                              backgroundColor: Pal.soft,
                              color: const Color(0xFFF59E0B),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Full-screen pager with pinch zoom for screenshots.
Future<void> showScreenshotViewer(
  BuildContext context,
  List<String> urls,
  int initial,
) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _ShotPager(urls: urls, initial: initial),
  );
}

/// Owns (and disposes) the page controller, which the old dialog builder leaked on
/// every open.
class _ShotPager extends StatefulWidget {
  final List<String> urls;
  final int initial;
  const _ShotPager({required this.urls, required this.initial});

  @override
  State<_ShotPager> createState() => _ShotPagerState();
}

class _ShotPagerState extends State<_ShotPager> {
  late final PageController _ctrl = PageController(initialPage: widget.initial);
  late int _page = widget.initial;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final urls = widget.urls;
    return Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: Stack(
        children: [
          PageView.builder(
            controller: _ctrl,
            itemCount: urls.length,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (_, i) => InteractiveViewer(
              maxScale: 5,
              child: Center(
                child: NetImage(urls[i], fit: BoxFit.contain),
              ),
            ),
          ),
          Positioned(
            top: 12,
            right: 12,
            child: SafeArea(
              child: IconButton(
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close, color: Colors.white),
              ),
            ),
          ),
          if (urls.length > 1)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Semantics(
                    label: 'Screenshot ${_page + 1} of ${urls.length}',
                    excludeSemantics: true,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < urls.length; i++)
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeOut,
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            width: i == _page ? 18 : 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: i == _page ? Colors.white : Colors.white38,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Small tile used in the info row (size / version / ads / reviews).
class InfoTile extends StatelessWidget {
  final String label;
  final String value;
  const InfoTile({super.key, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: Pal.surface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            Text(
              value.isEmpty ? '—' : value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontWeight: FontWeight.w800, fontSize: 13, color: Pal.ink),
            ),
            const SizedBox(height: 2),
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, color: Pal.sub)),
          ],
        ),
      ),
    );
  }
}

/// "AD" badge (the Kotlin `img_ad_badge`).
class AdBadge extends StatelessWidget {
  const AdBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Image.asset('assets/branding/ad_badge.png', width: 40);
  }
}

/// "Verified by Dark Store" card.
class VerifiedCard extends StatelessWidget {
  final String lang;
  const VerifiedCard({super.key, required this.lang});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Pal.surface,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Icon(Icons.verified, color: Pal.accent, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(L10n.get('det_verified', lang),
                    style: TextStyle(
                        fontWeight: FontWeight.w800, color: Pal.ink)),
                Text(L10n.get('det_verified_sub', lang),
                    style: TextStyle(fontSize: 12, color: Pal.sub)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}


/// Shows a developer's ID (their account uid) as a small copyable chip.
class DeveloperIdChip extends StatelessWidget {
  final String uid;
  const DeveloperIdChip({super.key, required this.uid});

  String get _short =>
      uid.length > 14 ? '${uid.substring(0, 6)}…${uid.substring(uid.length - 4)}' : uid;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () async {
        await Clipboard.setData(ClipboardData(text: uid));
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(tr('det_devid_copied'))),
          );
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.badge_outlined, size: 13, color: Pal.mute),
            const SizedBox(width: 4),
            Text('ID: $_short',
                style: TextStyle(fontSize: 11.5, color: Pal.mute)),
            const SizedBox(width: 4),
            Icon(Icons.copy_rounded, size: 11, color: Pal.mute),
          ],
        ),
      ),
    );
  }
}
