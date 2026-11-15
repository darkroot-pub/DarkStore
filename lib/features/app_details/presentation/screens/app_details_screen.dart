import 'package:flutter/material.dart';
import '../../../../core/utils/safe_back.dart';
import '../../../../widgets/app_dialog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:share_plus/share_plus.dart';
import '../../../../widgets/report_app_sheet.dart';
import '../../../../widgets/video_popup.dart';
import 'package:go_router/go_router.dart';
import '../../../../data/models/share_config.dart';
import '../../../../core/utils/image_url.dart';
import '../../../../core/utils/providers.dart';
import '../../../../data/models/app_model.dart';
import '../../../../data/models/review_model.dart';
import '../../../../data/repositories/download_repository.dart';
import '../../../../theme/app_theme.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../widgets/error_view.dart';
import '../../../../core/utils/video_utils.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/services/install_status_service.dart';
import 'package:flutter/services.dart';
import '../../../../core/l10n/l10n.dart';
import '../widgets/app_extras.dart';
import '../widgets/app_notes_card.dart';
import '../widgets/orion_release_card.dart';
import '../../../../data/orion/orion_service.dart';
import '../../../unlock/presentation/widgets/unlock_sheet.dart';
import '../../../../widgets/net_image.dart';
import '../../../../widgets/adaptive_shot.dart';
import '../../../../widgets/store_scaffold.dart';
import '../../../../core/state/premium_providers.dart';
import '../../../../theme/palette.dart';
import '../../../orion/presentation/widgets/orion_motion.dart' show OrionSkeleton;
import '../../../../data/datasources/orion_datasource.dart';
import '../../../../data/datasources/fdroid_datasource.dart';
import '../../../../core/utils/dispose_later.dart';
import '../../../../widgets/tappable.dart';
import '../../../../core/errors/app_error.dart';
import '../../../../core/state/announce_provider.dart';
import '../../../../core/recommend/view_history.dart';
import '../../../../widgets/suggestion_shelf.dart';

class AppDetailsScreen extends ConsumerStatefulWidget {
  final String appId;

  /// Hero tag of the icon the user tapped (storefront cards fly it here).
  final String? heroTag;

  const AppDetailsScreen({super.key, required this.appId, this.heroTag});

  @override
  ConsumerState<AppDetailsScreen> createState() => _AppDetailsScreenState();
}

class _AppDetailsScreenState extends ConsumerState<AppDetailsScreen>
    with WidgetsBindingObserver {
  /// Message of the last REAL failure (never shown for a user cancel).
  String? _downloadError;
  /// install | update | open | unknown
  String _installAction = 'unknown';
  String? _installedVersionName;
  String _orionLatest = '';
  bool _refreshingInstall = false;
  AppModel? _lastApp;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // remember that this app page was opened (feeds the suggestions, stays on the phone)
    Future.microtask(() {
      if (mounted) ref.read(viewHistoryProvider.notifier).add(widget.appId);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Back from the installer (or Settings): the button must say Open / Update now.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _lastApp != null) {
      ref.read(downloadRepositoryProvider).settleInstall(_lastApp!.id);
      _refreshInstallStatus(_lastApp!);
    }
  }

  Future<void> _startDownload(AppModel app) async {
    // Orion / catalog entries that only point at a releases page or website:
    // open the page in the browser instead of failing an in-app APK fetch.
    if (app.prefersExternalOpen) {
      await _openExternalDownload(app);
      return;
    }
    final repo = ref.read(downloadRepositoryProvider);
    // A second tap while it is already downloading does nothing.
    if (repo.isBusy(app.id)) return;
    // Ads-ON apps must be unlocked first (rewarded ad). Ads-OFF apps pass straight through.
    if (!await ensureUnlocked(context, ref, app)) return;
    if (!mounted || repo.isBusy(app.id)) return;
    setState(() => _downloadError = null);
    try {
      // The repository owns the download (it keeps running if this page is
      // closed); this page only displays the repository's state.
      await repo.startDownload(app);
      if (mounted && repo.getTask(app.id)?.status == DownloadStatus.completed) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('det_dl_done'))),
        );
      }
    } catch (e) {
      if (mounted) setState(() => _downloadError = DownloadRepository.friendlyError(e));
    }
  }

  Future<void> _openExternalDownload(AppModel app) async {
    final raw = app.apkUrl.trim();
    if (raw.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No download page available for this app.')),
        );
      }
      return;
    }
    final uri = Uri.tryParse(raw);
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Invalid download link.')),
        );
      }
      return;
    }
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the download page.')),
      );
    }
  }

  Future<void> _install(AppModel app) async {
    try {
      if (_installAction == 'update') {
        await InstallStatusService.recordInstallAttempt(
            app.packageName, app.version, _installedVersionName ?? '');
      }
      await ref.read(downloadRepositoryProvider).installApk(app.id);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(DownloadRepository.friendlyError(e))),
        );
      }
    }
  }

  Future<void> _share(AppModel app) async {
    final id = app.id.isNotEmpty ? app.id : app.packageName;
    final cfg = ref.read(shareConfigProvider).valueOrNull ?? const ShareConfig();
    await Share.share(
      cfg.appText(app.name, id, developer: app.developer, category: app.category),
      subject: app.name,
    );
  }

  Future<void> _refreshInstallStatus(AppModel app) async {
    if (_refreshingInstall) return; // one check at a time (was re-queued on every rebuild)
    _refreshingInstall = true;
    var action = 'install';
    String? installedName;
    try {
      final info = await InstallStatusService.getInstalled(app.packageName);
      installedName = info?.versionName;
      if (app.isOrion) {
        // Orion apps have no version code: decide from names + the build we installed.
        _orionLatest = await OrionService.offeredVersion(app);
        action = await OrionService.actionFor(app, installedName);
      } else {
        action = await InstallStatusService.actionFor(
          packageName: app.packageName,
          storeVersionCode: app.versionCode,
          storeVersionName: app.version,
          allowNameOnly: !app.isFdroid,
        );
      }
    } catch (_) {
      // never stay on 'unknown': that re-ran this check on every rebuild
    } finally {
      _refreshingInstall = false;
    }
    if (!mounted) return;
    setState(() {
      _installAction = action;
      _installedVersionName = installedName;
    });
  }

  Future<void> _openInstalled(AppModel app) async {
    try {
      const ch = MethodChannel('com.darkstore.darkroot/packages');
      await ch.invokeMethod('launchApp', {'packageName': app.packageName});
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open app: ${friendly(e)}')),
        );
      }
    }
  }

  /// Retry also reloads the catalogue the app comes from: a failed catalogue
  /// load is cached by its provider, so only refreshing this page's own
  /// provider would just show the same error again.
  void _retryLoad() {
    final id = widget.appId;
    if (id.startsWith(FdroidDatasource.idPrefix)) {
      ref.invalidate(fdroidAppsProvider);
    } else if (id.startsWith(OrionDatasource.idPrefix)) {
      ref.invalidate(orionCatalogProvider);
      ref.invalidate(orionAppsProvider);
    }
    ref.invalidate(appByIdProvider(id));
  }

  @override
  Widget build(BuildContext context) {
    final appAsync = ref.watch(appByIdProvider(widget.appId));
    final reviewsAsync = ref.watch(reviewsProvider(widget.appId));
    final user = ref.watch(currentUserProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: StoreBackground(
        child: appAsync.when(
        // Orion-style: the page frame (back button, icon and text blocks)
        // is on screen at once, never a bare spinner with no way back.
        loading: () => const _DetailsSkeleton(),
        error: (e, _) => _DetailsMessage(
          message: friendly(e),
          onRetry: _retryLoad,
        ),
        data: (app) {
          if (app == null) {
            return _DetailsMessage(
              message: tr('det_not_found'),
              onRetry: _retryLoad,
            );
          }
          _lastApp = app;
          if (_installAction == 'unknown' && !_refreshingInstall) {
            WidgetsBinding.instance
                .addPostFrameCallback((_) => _refreshInstallStatus(app));
          }

          return CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: Stack(
                  children: [
                    // Orion-style soft icon glow behind the app identity.
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Pal.accent.withOpacity(.16),
                              Pal.surface.withOpacity(.06),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        16, MediaQuery.of(context).padding.top + 8, 16, 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              _DetailCircleButton(
                                icon: Icons.arrow_back_rounded,
                                onTap: () => context.safeBack(),
                              ),
                              const Spacer(),
                              _DetailCircleButton(
                                icon: Icons.flag_outlined,
                                onTap: () => showReportAppSheet(
                                  context, ref, appId: app.id, appName: app.name),
                              ),
                              const SizedBox(width: 9),
                              _DetailCircleButton(
                                icon: Icons.share_outlined,
                                onTap: () => _share(app),
                              ),
                            ],
                          ),
                          const SizedBox(height: 28),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Hero(
                                tag: widget.heroTag ?? 'darkstore-app-${app.id}',
                                child: Material(
                                  color: Colors.transparent,
                                  child: AppIcon(url: app.logo, size: 104, radius: 25),
                                ),
                              ),
                              const SizedBox(width: 18),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(app.name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(color: Pal.ink, fontSize: 23,
                                        height: 1.12, fontWeight: FontWeight.w900)),
                                    const SizedBox(height: 6),
                                    _DeveloperNameLink(app: app),
                                    const SizedBox(height: 10),
                                    Wrap(spacing: 7, runSpacing: 6, children: [
                                      if (app.category.isNotEmpty)
                                        _MetaChip(icon: Icons.category_outlined, label: app.category),
                                      if (app.isOrion || app.isFdroid)
                                        const _MetaChip(icon: Icons.public_rounded, label: 'Open source'),
                                      if (app.rating > 0)
                                        _MetaChip(icon: Icons.star_rounded,
                                          label: app.rating.toStringAsFixed(1),
                                          iconColor: AppColors.star),
                                    ]),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              SliverToBoxAdapter(child: AppFactsCard(app: app)),
              SliverToBoxAdapter(
                // Only this block listens to the download (≤4 updates/s); the
                // rest of the page is not rebuilt while a download runs.
                child: AnimatedBuilder(
                  animation: ref.read(downloadRepositoryProvider),
                  builder: (context, _) {
                    final task =
                        ref.read(downloadRepositoryProvider).getTask(app.id);
                    final verifying = task?.status == DownloadStatus.verifying;
                    final preparing = task?.status == DownloadStatus.queued;
                    final downloading =
                        task?.status == DownloadStatus.downloading ||
                            preparing ||
                            verifying;
                    final isCompleted =
                        task?.status == DownloadStatus.completed ||
                            task?.status == DownloadStatus.installing;
                    final err = _downloadError ??
                        (task?.status == DownloadStatus.failed
                            ? task?.errorMessage
                            : null);
                    return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (downloading) ...[
                        LinearProgressIndicator(
                          // real progress only; unknown size = indeterminate bar
                          value: (!verifying && !preparing && (task?.totalBytes ?? 0) > 0)
                              ? task!.progress
                              : null,
                          minHeight: 6,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          preparing
                              ? 'Preparing download…'
                              : verifying
                              ? 'Verifying…'
                              : ((task?.totalBytes ?? 0) > 0
                                  ? 'Downloading… ${(task!.progress * 100).toStringAsFixed(0)}%'
                                  : 'Downloading… ${((task?.receivedBytes ?? 0) / (1024 * 1024)).toStringAsFixed(1)} MB'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Pal.sub,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          // cancelling is not an error: no message, button returns to Install
                          onPressed: verifying
                              ? null
                              : () => ref
                                  .read(downloadRepositoryProvider)
                                  .cancelDownload(app.id),
                          child: Text(tr('cancel')),
                        ),
                      ] else if (isCompleted) ...[
                        ElevatedButton.icon(
                          onPressed: () => _install(app),
                          icon: const Icon(Icons.install_mobile),
                          label: Text(tr('install')),
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                          ),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          onPressed: () => _startDownload(app),
                          child: Text(tr('redownload')),
                        ),
                      ] else if (app.isUpcoming) ...[
                        ElevatedButton.icon(
                          onPressed: ref
                                  .watch(preRegisteredProvider)
                                  .contains(app.id)
                              ? null
                              : () {
                                  ref
                                      .read(preRegisteredProvider.notifier)
                                      .add(app.id);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                        content: Text(
                                            "You're registered. We'll tell you at launch.")),
                                  );
                                },
                          icon: const Icon(Icons.check),
                          label: Text(ref
                                  .watch(preRegisteredProvider)
                                  .contains(app.id)
                              ? tr('det_prereg_done')
                              : (app.expectedRelease.isNotEmpty
                                  ? '${tr('det_prereg')} · ${app.expectedRelease}'
                                  : tr('det_prereg'))),
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                            backgroundColor: const Color(0xFF9C27B0),
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ] else if (app.isPremium && _installAction != 'open') ...[
                        ElevatedButton.icon(
                          onPressed: () => showInfoDialog(
                            context,
                            icon: Icons.shopping_cart_checkout_rounded,
                            iconColor: const Color(0xFFFF9800),
                            title: 'Paid Apps — Coming Soon',
                            message:
                                "Purchasing premium apps isn't available yet. We're building real payment support and will let you know the moment it is ready.",
                          ),
                          icon: const Icon(Icons.shopping_cart_outlined),
                          label: Text(
                              'Buy for ${app.price.isEmpty ? '\$1.99' : app.price}'),
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                            backgroundColor: const Color(0xFFFF9800),
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ] else if (app.isInstallable) ...[
                        if (_installAction == 'open') ...[
                          ElevatedButton.icon(
                            onPressed: () => _openInstalled(app),
                            icon: const Icon(Icons.open_in_new),
                            label: Text(
                              _installedVersionName != null
                                  ? '${tr('open_app')} (v$_installedVersionName)'
                                  : tr('open_app'),
                            ),
                            style: ElevatedButton.styleFrom(
                              minimumSize: const Size.fromHeight(48),
                              backgroundColor: Pal.ink,
                            ),
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton(
                            onPressed: () => _startDownload(app),
                            child: Text(tr('redownload')),
                          ),
                        ] else ...[
                          ElevatedButton.icon(
                            onPressed: () => _startDownload(app),
                            icon: Icon(
                              app.prefersExternalOpen
                                  ? Icons.open_in_browser_rounded
                                  : (_installAction == 'update'
                                      ? Icons.system_update
                                      : Icons.download_rounded),
                            ),
                            label: Text(
                              app.prefersExternalOpen
                                  ? 'Get APK / Open page'
                                  : (_installAction == 'update'
                                      ? '${tr('update_to')} v${app.isOrion && _orionLatest.isNotEmpty ? _orionLatest.replaceFirst(RegExp(r'^[vV]'), '') : app.version}'
                                      : tr('install')),
                            ),
                            style: ElevatedButton.styleFrom(
                              minimumSize: const Size.fromHeight(48),
                            ),
                          ),
                        ],
                      ] else if (app.apkUrl.isNotEmpty) ...[
                        // Non-installable but has a page (e.g. suspended still linking out)
                        ElevatedButton.icon(
                          onPressed: () => _openExternalDownload(app),
                          icon: const Icon(Icons.open_in_browser_rounded),
                          label: const Text('Open download page'),
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                          ),
                        ),
                      ] else ...[
                        ElevatedButton(
                          onPressed: null,
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                          ),
                          child: Text(
                            app.isSuspended
                                ? 'Unavailable'
                                : (app.isOnHold
                                    ? 'Temporarily unavailable'
                                    : 'Not available'),
                          ),
                        ),
                      ],
                      if (err != null && !downloading) ...[
                        const SizedBox(height: 8),
                        Text(
                          err,
                          style: const TextStyle(
                            color: AppColors.error,
                            fontSize: 12,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ],
                  ),
                );
                  },
                ),
              ),
              if (app.isSuspended)
                SliverToBoxAdapter(child: SuspendedBanner(app: app)),
              if (app.isOrion)
                SliverToBoxAdapter(child: OrionReleaseCard(app: app, onChanged: () => _refreshInstallStatus(app))),
              if (app.screenshots.isNotEmpty)
                SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: EdgeInsets.fromLTRB(16, 20, 16, 8),
                        child: Text(
                          tr('det_screenshots'),
                          style: TextStyle(
                            color: Pal.ink,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      PrefetchShots(
                        urls: app.screenshots,
                        child: SizedBox(
                        height: 220,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: app.screenshots.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(width: 10),
                          itemBuilder: (context, i) {
                            final url = app.screenshots[i];
                            return Align(
                              alignment: Alignment.center,
                              child: Tappable(
                                radius: BorderRadius.circular(12), label: 'View screenshot ${i + 1}',
                                onTap: () => showScreenshotViewer(
                                    context, app.screenshots, i),
                                child: AdaptiveShot(url, height: 220),
                              ),
                            );
                          },
                        ),
                        ),
                      ),
                    ],
                  ),
                ),
              SliverToBoxAdapter(
                child: ExpandableText(
                  title: ref.tr('det_about'),
                  text: app.description,
                  lessLabel: ref.tr('det_less'),
                  moreLabel: ref.tr('more'),
                ),
              ),
              // Promo / trailer video
              if (app.videoUrl.trim().isNotEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('det_trailer'),
                          style: TextStyle(
                            color: Pal.ink,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 10),
                        InlineTrailer(url: app.videoUrl),
                      ],
                    ),
                  ),
                ),

              SliverToBoxAdapter(child: WhatsNewSection(app: app)),
              SliverToBoxAdapter(child: DeveloperCard(app: app)),
              SliverToBoxAdapter(child: AppNotesCard(appId: app.id)),
              SliverToBoxAdapter(child: MoreFromDeveloper(app: app)),
              SliverToBoxAdapter(child: SimilarAppsShelf(app: app)),

              // Reviews header
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          ref.tr('det_reviews'),
                          style: TextStyle(
                            color: Pal.ink,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (user != null)
                        TextButton(
                          onPressed: () => _showReviewDialog(
                            context,
                            app,
                            user.uid,
                            user.displayName ?? user.email ?? 'User',
                          ),
                          child: Text(tr('det_write')),
                        ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: RatingHistogram(
                  reviews: reviewsAsync.valueOrNull?.cast<ReviewModel>() ??
                      const <ReviewModel>[],
                  average: app.rating,
                ),
              ),
              reviewsAsync.when(
                loading: () => const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
                error: (_, __) => SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      tr('det_rev_err'),
                      style: TextStyle(color: Pal.mute),
                    ),
                  ),
                ),
                data: (reviews) {
                  final list = reviews.cast<ReviewModel>();
                  if (list.isEmpty) {
                    return SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                          tr('det_no_rev'),
                          style: TextStyle(color: Pal.mute),
                        ),
                      ),
                    );
                  }
                  return SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, i) {
                        final r = list[i];
                        final rPremium =
                            ref.watch(premiumUidsProvider).contains(r.userId);
                        return Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 6),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: rPremium ? Pal.gold.withOpacity(0.10) : Pal.surface,
                              border: rPremium
                                  ? Border.all(color: Pal.gold.withOpacity(0.35))
                                  : null,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      r.userName,
                                      style: TextStyle(
                                        color: Pal.ink,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13,
                                      ),
                                    ),
                                    if (rPremium) ...[
                                      const SizedBox(width: 4),
                                      Icon(Icons.star_rounded, size: 14, color: Pal.gold),
                                    ],
                                    const Spacer(),
                                    ...List.generate(
                                      5,
                                      (s) => Icon(
                                        s < r.stars
                                            ? Icons.star_rounded
                                            : Icons.star_outline_rounded,
                                        size: 14,
                                        color: AppColors.star,
                                      ),
                                    ),
                                  ],
                                ),
                                if (r.msg.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    r.msg,
                                    style: TextStyle(
                                      color: Pal.sub,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                      childCount: list.length,
                    ),
                  );
                },
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 40)),
            ],
          );
        },
      ),
      ),
    );
  }

  void _showReviewDialog(
    BuildContext context,
    AppModel app,
    String userId,
    String userName,
  ) {
    final flags = ref.read(featureFlagsProvider).valueOrNull;
    if (flags != null && !flags.allows('reviews', userId)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(flags.offMessage.isEmpty ? tr('feat_off_m') : flags.offMessage)));
      return;
    }
    int stars = 5;
    final controller = TextEditingController();

    showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AppDialog(
              icon: Icons.rate_review_rounded,
              iconColor: AppColors.star,
              title: tr('det_write_rev'),
              message: tr('det_share_exp'),
              primaryText: tr('submit'),
              secondaryText: tr('cancel'),
              onSecondary: () => Navigator.pop(ctx),
              onPrimary: () async {
                try {
                  await ref.read(reviewRepositoryProvider).submitReview(
                        appId: app.id,
                        userId: userId,
                        userName: userName,
                        msg: controller.text,
                        stars: stars,
                      );
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(tr('det_rev_done'))),
                    );
                  }
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Failed: ${friendly(e)}')),
                    );
                  }
                }
              },
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(5, (i) {
                      return IconButton(tooltip: '${i + 1} ${i == 0 ? 'star' : 'stars'}', 
                        onPressed: () => setDialogState(() => stars = i + 1),
                        icon: Icon(
                          i < stars
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          color: AppColors.star,
                          size: 32,
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: controller,
                    maxLines: 3,
                    style: TextStyle(color: Pal.ink),
                    decoration: appFieldDecoration(tr('det_your_rev'),
                        hint: tr('det_thoughts')),
                  ),
                ],
              ),
            );
          },
        );
      },
    ).whenComplete(() => disposeLater(controller));
  }
}

class _MetaChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Color? iconColor;

  const _MetaChip({required this.label, this.icon, this.iconColor});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Pal.soft,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: iconColor ?? Pal.sub),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              color: Pal.sub,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}


/// Developer name under the app title: tappable (opens the developer page)
/// and shows the developer's ID.
class _DeveloperNameLink extends ConsumerWidget {
  final AppModel app;
  const _DeveloperNameLink({required this.app});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dev = ref.watch(developerByUidProvider(app.ownerUid)).valueOrNull;
    final name = dev?.bestName ?? app.developer;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: dev == null
              ? null
              : () => context.push('/developer/${dev.uid}'),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Pal.accent,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      decoration: dev == null
                          ? TextDecoration.none
                          : TextDecoration.underline,
                      decorationColor: Pal.accent,
                    ),
                  ),
                ),
                if (dev != null) ...[
                  const SizedBox(width: 2),
                  Icon(Icons.chevron_right_rounded,
                      size: 18, color: Pal.accent),
                ],
              ],
            ),
          ),
        ),
        if (dev != null)
          DeveloperIdChip(uid: dev.uid),
      ],
    );
  }
}


class _DetailCircleButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _DetailCircleButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
    color: Pal.surface.withOpacity(.86),
    shape: const CircleBorder(),
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: SizedBox(width: 42, height: 42,
        child: Icon(icon, color: Pal.ink, size: 20)),
    ),
  );
}


/// Loading frame of the details page: same layout as the real page, so the
/// page does not jump when the data arrives.
class _DetailsSkeleton extends StatelessWidget {
  const _DetailsSkeleton();

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top + 8;
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(16, top, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            _DetailCircleButton(
              icon: Icons.arrow_back_rounded,
              onTap: () => context.safeBack(),
            ),
          ]),
          const SizedBox(height: 28),
          Row(children: [
            const OrionSkeleton(width: 104, height: 104, radius: 25),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  OrionSkeleton(height: 22, radius: 8),
                  SizedBox(height: 10),
                  OrionSkeleton(width: 130, height: 14, radius: 7),
                  SizedBox(height: 14),
                  OrionSkeleton(width: 90, height: 24, radius: 12),
                ],
              ),
            ),
          ]),
          const SizedBox(height: 26),
          const OrionSkeleton(height: 48, radius: 24),
          const SizedBox(height: 26),
          SizedBox(
            height: 200,
            child: ListView(
              scrollDirection: Axis.horizontal,
              physics: const NeverScrollableScrollPhysics(),
              children: const [
                OrionSkeleton(width: 112, height: 200, radius: 14),
                SizedBox(width: 10),
                OrionSkeleton(width: 112, height: 200, radius: 14),
                SizedBox(width: 10),
                OrionSkeleton(width: 112, height: 200, radius: 14),
                SizedBox(width: 10),
                OrionSkeleton(width: 112, height: 200, radius: 14),
              ],
            ),
          ),
          const SizedBox(height: 26),
          const OrionSkeleton(width: 120, height: 18, radius: 8),
          const SizedBox(height: 12),
          const OrionSkeleton(height: 12, radius: 6),
          const SizedBox(height: 8),
          const OrionSkeleton(height: 12, radius: 6),
          const SizedBox(height: 8),
          const OrionSkeleton(width: 220, height: 12, radius: 6),
        ],
      ),
    );
  }
}

/// Error / not-found state of the details page, always with a Back button.
class _DetailsMessage extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _DetailsMessage({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top + 8;
    return Stack(children: [
      Positioned(
        left: 16,
        top: top,
        child: _DetailCircleButton(
          icon: Icons.arrow_back_rounded,
          onTap: () => context.safeBack(),
        ),
      ),
      ErrorView(message: message, onRetry: onRetry),
    ]);
  }
}
