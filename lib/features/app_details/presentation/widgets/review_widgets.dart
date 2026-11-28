import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/app_error.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/state/announce_provider.dart';
import '../../../../core/state/installed_snapshot.dart';
import '../../../../core/state/premium_providers.dart';
import '../../../../core/utils/dispose_later.dart';
import '../../../../core/utils/providers.dart';
import '../../../../data/models/app_model.dart';
import '../../../../data/models/review_config.dart';
import '../../../../data/models/review_model.dart';
import '../../../../theme/palette.dart';
import '../../../../widgets/app_dialog.dart';
import '../../../../widgets/ui_kit.dart';
import 'app_extras.dart' show RatingHistogram;

/// Everything under "Reviews" on an app page: summary, filters, sorting, review cards with
/// Helpful / Report / developer reply, and the paging of long lists.
/// What is switched on comes from the admin's `reviewConfig`; the database enforces the same rules.
class ReviewsSection extends ConsumerStatefulWidget {
  final AppModel app;

  /// Opens the "write a review" dialog (null = signed out).
  final VoidCallback? onWrite;
  const ReviewsSection({super.key, required this.app, this.onWrite});

  @override
  ConsumerState<ReviewsSection> createState() => _ReviewsSectionState();
}

class _ReviewsSectionState extends ConsumerState<ReviewsSection> {
  static const _page = 8;
  String? _sort; // null = the admin's default
  int _star = 0; // 0 = all stars
  bool _withText = false;
  bool _verifiedOnly = false;
  int _shown = _page;

  void _filter(VoidCallback f) => setState(() {
        f();
        _shown = _page;
      });

  List<ReviewModel> _apply(List<ReviewModel> all, String sort, String uid) {
    var list = all.where((r) {
      if (_star > 0 && r.stars != _star) return false;
      if (_withText && r.msg.trim().isEmpty) return false;
      if (_verifiedOnly && !r.installed) return false;
      return true;
    }).toList();
    int byNew(ReviewModel a, ReviewModel b) => b.timestamp.compareTo(a.timestamp);
    list.sort((a, b) {
      int c;
      switch (sort) {
        case 'newest':
          c = byNew(a, b);
        case 'highest':
          c = b.stars.compareTo(a.stars);
        case 'lowest':
          c = a.stars.compareTo(b.stars);
        default:
          c = b.helpfulCount.compareTo(a.helpfulCount);
      }
      return c != 0 ? c : byNew(a, b);
    });
    // the person's own review always comes first
    final i = uid.isEmpty ? -1 : list.indexWhere((r) => r.userId == uid);
    if (i > 0) list.insert(0, list.removeAt(i));
    return list;
  }

  String _sortLabel(String s) {
    switch (s) {
      case 'newest':
        return ref.tr('rv_sort_newest');
      case 'highest':
        return ref.tr('rv_sort_highest');
      case 'lowest':
        return ref.tr('rv_sort_lowest');
      default:
        return ref.tr('rv_sort_helpful');
    }
  }

  @override
  Widget build(BuildContext context) {
    final tr = ref.tr;
    final app = widget.app;
    final cfg = ref.watch(reviewConfigProvider).valueOrNull ?? const ReviewConfig();
    final async = ref.watch(reviewsProvider(app.id));
    final user = ref.watch(currentUserProvider);
    final uid = user?.uid ?? '';
    final installedMap = ref.watch(installedSnapshotProvider).valueOrNull;
    final isInstalled = app.packageName.isNotEmpty && (installedMap?.containsKey(app.packageName) ?? false);
    final votes = ref.watch(myReviewVotesProvider).valueOrNull ?? const <String>{};
    final premium = ref.watch(premiumUidsProvider);

    final all = async.valueOrNull ?? const <ReviewModel>[];
    final visible = all.where((r) => !r.hidden).toList(); // hidden ones never count in the summary
    final mine = uid.isEmpty ? null : all.where((r) => r.userId == uid).firstOrNull;
    final sort = _sort ?? cfg.defaultSort;
    final list = _apply(all, sort, uid);
    final isOwner = uid.isNotEmpty && app.ownerUid == uid;

    final hasText = visible.any((r) => r.msg.trim().isNotEmpty);
    final hasVerified = cfg.showVerified && visible.any((r) => r.installed);
    final starCounts = List<int>.filled(6, 0);
    for (final r in visible) {
      starCounts[r.stars.clamp(1, 5).toInt()]++;
    }

    Widget writeArea() {
      if (user == null || widget.onWrite == null || !cfg.enabled) return const SizedBox.shrink();
      if (cfg.requireInstalled && !isInstalled && mine == null) {
        return Flexible(
          child: Text(tr('rv_need_install'),
              textAlign: TextAlign.end, style: TextStyle(color: Pal.mute, fontSize: 12)),
        );
      }
      return TextButton(onPressed: widget.onWrite, child: Text(tr('det_write')));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  tr('det_reviews'),
                  style: TextStyle(color: Pal.ink, fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ),
              writeArea(),
            ],
          ),
        ),
        RatingHistogram(reviews: visible, average: app.rating),
        if (async.isLoading && !async.hasValue)
          const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
        else if (async.hasError && !async.hasValue)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(tr('det_rev_err'), style: TextStyle(color: Pal.mute)),
          )
        else if (all.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(tr('rv_empty'), style: TextStyle(color: Pal.mute)),
          )
        else ...[
          // filters + sort
          if (visible.length >= 3 || _star > 0 || _withText || _verifiedOnly)
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 42,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.fromLTRB(16, 2, 8, 2),
                      children: [
                        _chip(tr('rv_all'), _star == 0 && !_withText && !_verifiedOnly, () {
                          _filter(() {
                            _star = 0;
                            _withText = false;
                            _verifiedOnly = false;
                          });
                        }),
                        for (var s = 5; s >= 1; s--)
                          if (starCounts[s] > 0)
                            _chip('$s★ ${starCounts[s]}', _star == s, () => _filter(() => _star = _star == s ? 0 : s)),
                        if (hasText) _chip(tr('rv_with_text'), _withText, () => _filter(() => _withText = !_withText)),
                        if (hasVerified)
                          _chip(tr('rv_only_verified'), _verifiedOnly, () => _filter(() => _verifiedOnly = !_verifiedOnly)),
                      ],
                    ),
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: tr('search_sort'),
                  initialValue: sort,
                  onSelected: (s) => _filter(() => _sort = s),
                  itemBuilder: (_) => [
                    for (final s in const ['helpful', 'newest', 'highest', 'lowest'])
                      PopupMenuItem(value: s, child: Text(_sortLabel(s))),
                  ],
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 8, 16, 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.swap_vert_rounded, size: 18, color: Pal.sub),
                        const SizedBox(width: 2),
                        Text(_sortLabel(sort),
                            style: TextStyle(color: Pal.sub, fontSize: 12.5, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(tr('rv_empty_filter'), style: TextStyle(color: Pal.mute)),
            )
          else
            for (final r in list.take(_shown))
              ReviewCard(
                key: ValueKey(r.id),
                review: r,
                cfg: cfg,
                uid: uid,
                voted: votes.contains(r.id),
                premium: premium.contains(r.userId),
                canReply: isOwner,
              ),
          if (list.length > _shown)
            Center(
              child: TextButton(
                onPressed: () => setState(() => _shown += 10),
                child: Text(tr('rv_more')),
              ),
            ),
        ],
      ],
    );
  }

  Widget _chip(String label, bool sel, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(label),
          selected: sel,
          onSelected: (_) => onTap(),
          labelStyle: TextStyle(
            fontSize: 12.5,
            fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
            color: sel ? Colors.white : Pal.sub,
          ),
          selectedColor: Pal.accent,
          backgroundColor: Pal.surface,
          checkmarkColor: Colors.white,
          side: BorderSide(color: sel ? Pal.accent : Pal.soft),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          visualDensity: VisualDensity.compact,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      );
}

/// One review: stars, text, "Installed" badge, the developer's reply and the action buttons.
class ReviewCard extends ConsumerWidget {
  final ReviewModel review;
  final ReviewConfig cfg;
  final String uid;
  final bool voted;
  final bool premium;
  final bool canReply; // the signed-in person is this app's developer

  const ReviewCard({
    super.key,
    required this.review,
    required this.cfg,
    required this.uid,
    required this.voted,
    required this.premium,
    required this.canReply,
  });

  static String _date(int ms) {
    if (ms <= 0) return '';
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = review;
    final tr = ref.tr;
    final signedIn = uid.isNotEmpty;
    final isMine = signedIn && r.userId == uid;
    final canVote = cfg.allowHelpful && signedIn && !isMine;
    final canReport = cfg.allowReports && signedIn && !isMine;
    final showReply = cfg.allowReplies && r.devReply.trim().isNotEmpty;

    final accentLine = isMine ? Pal.accent.withOpacity(0.55) : Pal.line;
    final goldEdge = Pal.gold.withOpacity(Pal.dark ? 0.55 : 0.50);
    final name = r.userName.trim().isEmpty ? '?' : r.userName.trim();
    final initial = String.fromCharCode(name.runes.first).toUpperCase();

    final body = Padding(
      padding: const EdgeInsets.fromLTRB(Sp.md, Sp.md, Sp.md, Sp.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _ReviewAvatar(initial: initial, premium: premium),
              const SizedBox(width: Sp.md - 2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            isMine ? '${r.userName} · ${tr('rv_your_review')}' : r.userName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: Pal.ink, fontWeight: FontWeight.w700, fontSize: 14.5),
                          ),
                        ),
                        if (premium) ...[
                          const SizedBox(width: Sp.sm),
                          DsPill(tr('rv_premium'), tone: Pal.gold, icon: Icons.workspace_premium_rounded),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Wrap(
                      spacing: Sp.sm,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Semantics(
                          label: '${r.stars} / 5',
                          excludeSemantics: true,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: List.generate(
                              5,
                              (s) => Icon(
                                s < r.stars ? Icons.star_rounded : Icons.star_outline_rounded,
                                size: 15,
                                color: Pal.star,
                              ),
                            ),
                          ),
                        ),
                        if (_date(r.timestamp).isNotEmpty)
                          Text(_date(r.timestamp), style: TextStyle(color: Pal.mute, fontSize: 11.5)),
                        if (cfg.showVerified && r.installed)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.verified_rounded, size: 13, color: Pal.success),
                              const SizedBox(width: 3),
                              Text(tr('rv_verified'),
                                  style: TextStyle(color: Pal.success, fontSize: 11.5, fontWeight: FontWeight.w700)),
                            ],
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (r.hidden && isMine)
            Padding(
              padding: const EdgeInsets.only(top: Sp.sm),
              child: Text(tr('rv_hidden_note'),
                  style: TextStyle(color: Pal.warning, fontSize: 12, fontWeight: FontWeight.w600)),
            ),
          if (r.msg.isNotEmpty) ...[
            const SizedBox(height: Sp.md - 2),
            Text(r.msg, style: TextStyle(color: Pal.ink, fontSize: 14, height: 1.4)),
          ],
          if (showReply)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: Sp.md),
              padding: const EdgeInsets.fromLTRB(Sp.md - 2, Sp.sm, Sp.md - 2, Sp.sm),
              decoration: BoxDecoration(
                color: Pal.soft.withOpacity(Pal.dark ? 0.55 : 0.7),
                borderRadius: BorderRadius.circular(Rd.sm),
                border: Border(left: BorderSide(color: Pal.accent, width: 3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.reply_rounded, size: 14, color: Pal.accentText),
                      const SizedBox(width: 4),
                      Text(tr('rv_dev_reply'),
                          style: TextStyle(color: Pal.accentText, fontSize: 11.5, fontWeight: FontWeight.w800)),
                      if (_date(r.devReplyAt).isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Text(_date(r.devReplyAt), style: TextStyle(color: Pal.mute, fontSize: 11)),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(r.devReply, style: TextStyle(color: Pal.ink, fontSize: 13, height: 1.35)),
                ],
              ),
            ),
          const SizedBox(height: Sp.xs),
          Divider(height: 1, thickness: 1, color: Pal.line),
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Wrap(
              spacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (canVote)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      foregroundColor: voted ? Pal.accent : Pal.sub,
                    ),
                    onPressed: () => _vote(context, ref),
                    icon: Icon(voted ? Icons.thumb_up_alt_rounded : Icons.thumb_up_alt_outlined, size: 17),
                    label: Text(
                      r.helpfulCount > 0 ? L10n.format(tr('rv_helpful_n'), ['${r.helpfulCount}']) : tr('rv_helpful'),
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  )
                else if (cfg.allowHelpful && r.helpfulCount > 0)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.thumb_up_alt_outlined, size: 15, color: Pal.mute),
                        const SizedBox(width: 4),
                        Text('${r.helpfulCount}', style: TextStyle(color: Pal.mute, fontSize: 12)),
                      ],
                    ),
                  ),
                if (canReply && cfg.allowReplies)
                  TextButton.icon(
                    style: TextButton.styleFrom(minimumSize: const Size(48, 40), padding: const EdgeInsets.symmetric(horizontal: 8)),
                    onPressed: () => _reply(context, ref),
                    icon: const Icon(Icons.reply_rounded, size: 17),
                    label: Text(r.devReply.isEmpty ? tr('rv_reply') : tr('rv_reply_edit'),
                        style: const TextStyle(fontSize: 12.5)),
                  ),
                if (canReport)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      foregroundColor: Pal.mute,
                    ),
                    onPressed: () => _report(context, ref),
                    icon: const Icon(Icons.flag_outlined, size: 16),
                    label: Text(tr('rv_report'), style: const TextStyle(fontSize: 12)),
                  ),
                if (isMine)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      foregroundColor: Pal.mute,
                    ),
                    onPressed: () => _delete(context, ref),
                    icon: const Icon(Icons.delete_outline_rounded, size: 17),
                    label: Text(tr('rv_delete'), style: const TextStyle(fontSize: 12)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Sp.lg, vertical: 6),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Pal.surface,
          borderRadius: BorderRadius.circular(Rd.lg),
          border: Border.all(color: premium ? goldEdge : accentLine, width: premium ? 1.2 : 1),
          boxShadow: premium
              ? [
                  BoxShadow(
                    color: Pal.gold.withOpacity(Pal.dark ? 0.10 : 0.16),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ]
              : El.card,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Rd.lg - 1),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (premium)
                // thin gold edge along the top: the only "premium" decoration besides the pill and the avatar ring
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [Color(0xFFF7D774), Color(0xFFE8A317), Color(0xFFF7D774)]),
                  ),
                  child: SizedBox(height: 3),
                ),
              body,
            ],
          ),
        ),
      ),
    );
  }
  // ───────────────────────── actions ─────────────────────────

  Future<void> _vote(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(reviewRepositoryProvider).toggleHelpful(review.id);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendly(e))));
    }
  }

  Future<void> _report(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final tr = ref.tr;
    final reason = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      backgroundColor: Pal.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheet) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 16, 8, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(tr('rv_report_why'),
                  style: TextStyle(color: Pal.ink, fontSize: 16, fontWeight: FontWeight.w800)),
            ),
            for (final e in {
              'spam': tr('rv_reason_spam'),
              'abuse': tr('rv_reason_abuse'),
              'fake': tr('rv_reason_fake'),
              'other': tr('rv_reason_other'),
            }.entries)
              ListTile(
                leading: Icon(Icons.flag_outlined, color: Pal.sub),
                title: Text(e.value, style: TextStyle(color: Pal.ink)),
                onTap: () => Navigator.pop(sheet, e.key),
              ),
          ],
        ),
      ),
    );
    if (reason == null) return;
    try {
      await ref.read(reviewRepositoryProvider).reportReview(review.id, reason);
      messenger.showSnackBar(SnackBar(content: Text(tr('rv_reported'))));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendly(e))));
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final tr = ref.tr;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AppDialog(
        icon: Icons.delete_outline_rounded,
        title: tr('rv_delete_q'),
        primaryText: tr('rv_delete'),
        destructive: true,
        onPrimary: () => Navigator.pop(ctx, true),
        secondaryText: tr('cancel'),
        onSecondary: () => Navigator.pop(ctx, false),
      ),
    );
    if (yes != true) return;
    try {
      await ref.read(reviewRepositoryProvider).deleteMyReview(review.id);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendly(e))));
    }
  }

  Future<void> _reply(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final tr = ref.tr;
    final controller = TextEditingController(text: review.devReply);
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AppDialog(
        icon: Icons.reply_rounded,
        title: tr('rv_reply'),
        message: review.msg.isEmpty ? null : review.msg,
        primaryText: tr('rv_reply_send'),
        onPrimary: () => Navigator.pop(ctx, controller.text),
        secondaryText: review.devReply.isEmpty ? tr('cancel') : tr('rv_reply_remove'),
        onSecondary: () => Navigator.pop(ctx, review.devReply.isEmpty ? null : ''),
        content: TextField(
          controller: controller,
          maxLines: 4,
          maxLength: 500,
          style: TextStyle(color: Pal.ink),
          decoration: InputDecoration(hintText: tr('rv_reply_hint')),
        ),
      ),
    );
    disposeLater(controller);
    if (text == null) return;
    try {
      await ref.read(reviewRepositoryProvider).replyToReview(review.id, text);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendly(e))));
    }
  }
}


/// Round initial badge for a reviewer. Premium reviewers get a gold ring; everyone else a quiet tinted circle.
class _ReviewAvatar extends StatelessWidget {
  final String initial;
  final bool premium;
  const _ReviewAvatar({required this.initial, required this.premium});

  @override
  Widget build(BuildContext context) {
    final inner = Container(
      width: premium ? 34 : 38,
      height: premium ? 34 : 38,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: premium ? Pal.surface : Pal.accent.withOpacity(Pal.dark ? 0.22 : 0.14),
      ),
      child: Text(
        initial,
        style: TextStyle(
          color: premium ? Pal.accentTextFor(Pal.gold, dark: Pal.dark, amoled: Pal.amoled) : Pal.accentText,
          fontWeight: FontWeight.w800,
          fontSize: 15,
        ),
      ),
    );
    if (!premium) return ExcludeSemantics(child: inner);
    return ExcludeSemantics(
      child: Container(
        width: 38,
        height: 38,
        padding: const EdgeInsets.all(2),
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFF7D774), Color(0xFFD97706)],
          ),
        ),
        child: inner,
      ),
    );
  }
}
