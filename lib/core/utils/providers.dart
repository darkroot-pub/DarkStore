import '../catalog/catalog_providers.dart';
import '../catalog/catalog_worker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'game_categories.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../data/datasources/fdroid_datasource.dart';
import '../state/source_settings.dart';
import '../state/source_blocklist_providers.dart';
import '../catalog/blocklist.dart';
import '../../data/datasources/orion_datasource.dart';
import '../../data/datasources/supabase_app_datasource.dart';
import '../../data/datasources/supabase_extra_datasource.dart';
import '../../data/datasources/supabase_review_datasource.dart';
import '../../data/models/app_model.dart';
import '../../data/orion/orion_models.dart';
import '../../data/orion/orion_catalog.dart';
import '../../data/orion/orion_logic.dart';
import '../../data/models/banner_model.dart';
import '../../data/models/notice_model.dart';
import '../../data/models/review_model.dart';
import '../../data/models/chat_preview_model.dart';
import '../../data/models/chat_message_model.dart';
import '../../data/models/collection_model.dart';
import '../../data/models/submission_model.dart';
import '../../data/models/user_model.dart';
import '../../data/repositories/app_repository.dart';
import '../../data/repositories/download_repository.dart';
import '../../data/repositories/review_repository.dart';
import '../../data/models/app_config_models.dart';
import '../services/auth_service.dart';
import '../services/notice_read_service.dart';

final authServiceProvider = Provider((ref) => AuthService());

final authStateProvider = StreamProvider<User?>((ref) {
  return ref.watch(authServiceProvider).authStateChanges;
});

final currentUserProvider = Provider<User?>((ref) {
  return ref.watch(authStateProvider).valueOrNull;
});

final appDatasourceProvider = Provider((ref) => SupabaseAppDatasource());
final extraDatasourceProvider = Provider((ref) => SupabaseExtraDatasource());
final reviewDatasourceProvider = Provider((ref) => SupabaseReviewDatasource());

final appRepositoryProvider = Provider((ref) {
  return AppRepository(datasource: ref.watch(appDatasourceProvider));
});

final reviewRepositoryProvider = Provider((ref) {
  return ReviewRepository(datasource: ref.watch(reviewDatasourceProvider));
});

final downloadRepositoryProvider =
    ChangeNotifierProvider<DownloadRepository>((ref) {
  return DownloadRepository();
});

final appsProvider = StreamProvider<List<AppModel>>((ref) {
  return ref.watch(appRepositoryProvider).watchApprovedApps();
});

Future<AppModel?> _catalogLookup(Ref ref, String id) async {
  try {
    await ref.read(catalogBootProvider.future);
    return await CatalogHub.byId(id);
  } catch (_) {
    return null;
  }
}

final appByIdProvider =
    StreamProvider.family<AppModel?, String>((ref, id) {
  // F-Droid apps live in the F-Droid catalogue, not in Firebase.
  if (id.startsWith(FdroidDatasource.idPrefix)) {
    final reviewDs = ref.read(reviewDatasourceProvider);
    return (() async* {
      // The catalogue worker has the list: ask it for this ONE app instead of
      // loading all ~5,800 into the UI thread (which froze the page opening).
      AppModel? app = await _catalogLookup(ref, id);
      if (app == null) {
        final apps = await ref.read(fdroidAppsProvider.future); // fallback
        for (final a in apps) {
          if (a.id == id) {
            app = a;
            break;
          }
        }
      }
      if (app == null) {
        yield null;
        return;
      }
      // 1) Show the page at once: icon, name, summary are already known.
      yield app;
      // 2) Full texts, screenshots, permissions … arrive a moment later and
      //    fill the same page in place (Orion-style progressive details).
      var full = app;
      try {
        full = await FdroidDatasource().withDetails(app);
      } catch (_) {}
      // F-Droid has no ratings: use DarkStore users' reviews for this app.
      try {
        final reviews = await reviewDs.fetchReviews(id);
        if (reviews.isNotEmpty) {
          final avg = reviews.map((r) => r.stars).reduce((a, b) => a + b) /
              reviews.length;
          full = full.withRating(avg);
        }
      } catch (_) {}
      yield full;
    })();
  }
  // Orion Store apps live in the public Orion catalog, not in Firebase.
  if (id.startsWith(OrionDatasource.idPrefix)) {
    return (() async* {
      final hit = await _catalogLookup(ref, id);
      if (hit != null) {
        yield hit;
        return;
      }
      final apps = await ref.read(orionAppsProvider.future); // fallback
      for (final a in apps) {
        if (a.id == id) {
          yield a;
          return;
        }
      }
      yield null;
    })();
  }
  return ref.watch(appRepositoryProvider).watchAppById(id);
});

/// Set to true to make the next [fdroidAppsProvider] load re-download the index.
final fdroidForceRefreshProvider = StateProvider<bool>((ref) => false);

/// What the F-Droid catalogue load is doing right now (for progress UI).
final fdroidProgressProvider = StateProvider<FdroidProgress>(
    (ref) => const FdroidProgress(FdroidPhase.idle));

/// Fires once the first screen has been drawn plus a short idle moment, so the
/// catalogue work (Orion, F-Droid) never lands inside the first frames.
final startupIdleProvider = FutureProvider<void>((ref) async {
  await SchedulerBinding.instance.endOfFrame;
  await Future<void>.delayed(const Duration(milliseconds: 450));
});

/// Staged start-up: on the very first run (nothing cached) the big F-Droid download
/// waits until Orion has finished (or failed, or 30 s passed) plus a short idle
/// moment, so the catalogues never fight each other and the UI for CPU/network.
final fdroidGateProvider = FutureProvider<void>((ref) async {
  // (the catalogue worker pipeline stages Orion -> F-Droid itself; this gate only keeps
  // the lazy, UI-isolate F-Droid list from loading inside the first frames)
  await ref.read(startupIdleProvider.future);
});

/// Whole F-Droid catalogue, light version (cached on disk for 24 h).
final fdroidAppsProvider = FutureProvider<List<AppModel>>((ref) async {
  // Switched off in Settings (default): nothing is downloaded or read.
  if (!ref.watch(fdroidEnabledProvider)) return const <AppModel>[];
  final force = ref.read(fdroidForceRefreshProvider);
  final progress = ref.read(fdroidProgressProvider.notifier);
  // Providers must not change other providers while being built.
  await Future<void>.delayed(Duration.zero);
  // Cached starts too: join after Orion and one idle moment, not in the first frames.
  if (!force) {
    try {
      await ref.read(fdroidGateProvider.future);
    } catch (_) {}
  }
  try {
    final apps = await FdroidDatasource().load(
      force: force,
      onProgress: (p) => progress.state = p,
      // first run only: wait until Orion has finished before the big download
      beforeFirstDownload: () => ref.read(fdroidGateProvider.future),
    );
    progress.state = const FdroidProgress(FdroidPhase.ready);
    return apps;
  } catch (_) {
    progress.state = const FdroidProgress(FdroidPhase.error);
    rethrow;
  } finally {
    if (force) ref.read(fdroidForceRefreshProvider.notifier).state = false;
  }
});

/// Other open-source apps by the same developer (for the details page).
/// Apps whose developer is just the source name (F-Droid / IzzyOnDroid) are
/// never grouped.
final fdroidSameDeveloperProvider =
    Provider.family<List<AppModel>, ({String id, String dev})>((ref, k) {
  final dev = k.dev.trim().toLowerCase();
  if (dev.isEmpty) return const <AppModel>[];
  for (final r in FdroidDatasource.repos) {
    if (r.name.toLowerCase() == dev) return const <AppModel>[];
  }
  final all = ref.watch(fdroidAppsProvider).valueOrNull ?? const <AppModel>[];
  final out = <AppModel>[];
  for (final a in all) {
    if (a.id != k.id && a.developer.trim().toLowerCase() == dev) {
      out.add(a);
      if (out.length >= 24) break;
    }
  }
  return out;
});

/// Every known app (DarkStore + open-source catalogue) by id — used to show
/// real names and icons for downloads.
final appIndexProvider = Provider<Map<String, AppModel>>((ref) {
  final m = <String, AppModel>{};
  for (final a in ref.watch(fdroidAppsProvider).valueOrNull ?? const <AppModel>[]) {
    m[a.id] = a;
  }
  for (final a in ref.watch(orionAppsProvider).valueOrNull ?? const <AppModel>[]) {
    m[a.id] = a;
  }
  for (final a in ref.watch(appsProvider).valueOrNull ?? const <AppModel>[]) {
    m[a.id] = a;
  }
  return m;
});

/// F-Droid games → shown in the Games tab.
final fdroidGamesProvider = Provider<List<AppModel>>((ref) {
  final all = ref.watch(fdroidAppsProvider).valueOrNull ?? const <AppModel>[];
  return all.where((a) => isGameCategory(a.category)).toList();
});

/// Every other F-Droid app → shown on the Home feed.
final fdroidOtherProvider = Provider<List<AppModel>>((ref) {
  final all = ref.watch(fdroidAppsProvider).valueOrNull ?? const <AppModel>[];
  return all.where((a) => !isGameCategory(a.category)).toList();
});

/// Banners require auth — wait for user, then stream.
final bannersProvider = StreamProvider<List<BannerModel>>((ref) async* {
  final auth = ref.watch(authStateProvider);
  final user = auth.valueOrNull ?? FirebaseAuth.instance.currentUser;
  if (user == null) {
    await ref.read(authServiceProvider).ensureSignedIn();
  }
  yield* ref.watch(extraDatasourceProvider).watchBanners();
});

final noticesProvider = FutureProvider<List<NoticeModel>>((ref) {
  ref.watch(authStateProvider);
  return ref.watch(extraDatasourceProvider).fetchNotices();
});

final userProfileProvider =
    StreamProvider.family<UserModel?, String>((ref, uid) {
  return ref.watch(extraDatasourceProvider).watchUser(uid);
});

final myChatsProvider = StreamProvider<List<ChatPreviewModel>>((ref) {
  final user = ref.watch(currentUserProvider);
  if (user == null) return Stream.value([]);
  return ref.watch(extraDatasourceProvider).watchUserChats(user.uid);
});

final reviewsProvider =
    StreamProvider.family<List<ReviewModel>, String>((ref, appId) {
  return ref.watch(reviewRepositoryProvider).watchReviews(appId);
});

/// Ids of the reviews the signed-in user marked helpful (to show the thumb filled).
final myReviewVotesProvider = StreamProvider.autoDispose<Set<String>>((ref) {
  ref.watch(authStateProvider);
  return ref.watch(reviewRepositoryProvider).watchMyVotes();
});

final globalChatProvider = StreamProvider<List<ChatMessageModel>>((ref) {
  ref.watch(authStateProvider);
  return ref.watch(extraDatasourceProvider).watchGlobalChat();
});

final developersProvider = StreamProvider<List<UserModel>>((ref) {
  ref.watch(authStateProvider);
  return ref.watch(extraDatasourceProvider).watchDevelopers();
});

final dmMessagesProvider =
    StreamProvider.family<List<ChatMessageModel>, String>((ref, chatId) {
  ref.watch(authStateProvider);
  return ref.watch(extraDatasourceProvider).watchDmMessages(chatId);
});

final collectionsProvider = StreamProvider<List<CollectionModel>>((ref) {
  ref.watch(authStateProvider);
  return ref.watch(extraDatasourceProvider).watchCollections();
});

final isFollowingProvider =
    StreamProvider.family<bool, String>((ref, developerUid) {
  final user = ref.watch(currentUserProvider);
  if (user == null) return Stream.value(false);
  return ref
      .watch(extraDatasourceProvider)
      .watchIsFollowing(user.uid, developerUid);
});

final followerCountProvider =
    StreamProvider.family<int, String>((ref, developerUid) {
  return ref.watch(extraDatasourceProvider).watchFollowerCount(developerUid);
});

final mySubmissionsProvider = StreamProvider<List<SubmissionModel>>((ref) {
  final user = ref.watch(currentUserProvider);
  final email = user?.email;
  if (email == null || email.isEmpty) return Stream.value([]);
  return ref.watch(extraDatasourceProvider).watchMySubmissions(email);
});

/// Every app record (including suspended / not yet approved ones).
final allAppsProvider = StreamProvider<List<AppModel>>((ref) {
  ref.watch(authStateProvider);
  return ref.watch(appDatasourceProvider).watchAllApps();
});

/// Apps published by the signed-in developer (matched by e-mail).
final myAppsProvider = Provider<List<AppModel>>((ref) {
  final email = ref.watch(currentUserProvider)?.email?.toLowerCase() ?? '';
  if (email.isEmpty) return const [];
  final all = ref.watch(allAppsProvider).valueOrNull ?? const <AppModel>[];
  return all.where((a) => a.submittedBy.toLowerCase() == email).toList();
});

final followerIdsProvider =
    StreamProvider.family<List<String>, String>((ref, uid) {
  return ref.watch(extraDatasourceProvider).watchFollowerIds(uid);
});

final followingIdsProvider =
    StreamProvider.family<List<String>, String>((ref, uid) {
  return ref.watch(extraDatasourceProvider).watchFollowingIds(uid);
});

final maintenanceProvider = StreamProvider<MaintenanceConfig>((ref) {
  ref.watch(authStateProvider);
  return ref.watch(extraDatasourceProvider).watchMaintenance();
});

/// Total unread chat messages (for the nav badge).
final unreadChatCountProvider = Provider<int>((ref) {
  final chats = ref.watch(myChatsProvider).valueOrNull ?? const [];
  var n = 0;
  for (final c in chats) {
    n += c.unread;
  }
  return n;
});

/// Admin accounts only (indexed query on `users.role`) — NOT the whole
/// users node, which grew with every new user and slowed the first start.
final adminUsersProvider = StreamProvider<List<UserModel>>((ref) {
  ref.watch(authStateProvider);
  return ref.watch(extraDatasourceProvider).watchUsersWhere('role', 'admin');
});

/// Premium members only (query on `users.isPremiumMember`; see the
/// `.indexOn` line in firebase/database.rules.json).
final premiumUsersProvider = StreamProvider<List<UserModel>>((ref) {
  ref.watch(authStateProvider);
  return ref
      .watch(extraDatasourceProvider)
      .watchUsersWhere('isPremiumMember', true);
});

/// uids of admin accounts — shown with a blue verified tick in chat.
final adminUidsProvider = Provider<Set<String>>((ref) {
  final users = ref.watch(adminUsersProvider).valueOrNull ?? const [];
  return {for (final u in users) u.uid};
});

final allUsersProvider = StreamProvider<List<UserModel>>((ref) {
  ref.watch(authStateProvider);
  return ref.watch(extraDatasourceProvider).watchAllUsers();
});

/// Notice ids the user has already opened (stored on the device).
final readNoticeIdsProvider =
    NotifierProvider<ReadNoticeIdsNotifier, Set<String>>(
        ReadNoticeIdsNotifier.new);

/// Messages of one chat path (`chats/{id}/messages` or `globalChat/messages`).
final chatMessagesProvider =
    StreamProvider.family<List<ChatMessageModel>, String>((ref, path) {
  ref.watch(authStateProvider);
  return ref.watch(extraDatasourceProvider).watchMessages(path);
});

/// Key format: `chatId|peerUid`.
final peerTypingAtProvider = StreamProvider.family<int, String>((ref, key) {
  final parts = key.split('|');
  if (parts.length != 2 || parts[1].isEmpty) return Stream.value(0);
  return ref
      .watch(extraDatasourceProvider)
      .watchPeerTypingAt(parts[0], parts[1]);
});

/// Key format: `chatId|peerUid`.
final peerReadAtProvider = StreamProvider.family<int, String>((ref, key) {
  final parts = key.split('|');
  if (parts.length != 2 || parts[1].isEmpty) return Stream.value(0);
  return ref
      .watch(extraDatasourceProvider)
      .watchPeerReadAt(parts[0], parts[1]);
});


/// Developer account of an app (`app.ownerUid`): public profile read live
/// (own account via Realtime, other people refreshed every 90 s). The name is
/// `users.dev_name` — nothing is copied into the apps.
final developerByUidProvider =
    StreamProvider.family<UserModel?, String>((ref, uid) {
  if (uid.trim().isEmpty) return Stream.value(null);
  return ref.watch(extraDatasourceProvider).watchUser(uid);
});

/// The name to print for an app's developer: `users.dev_name` when the owner is
/// known, otherwise the [fallback] stored on the app (F-Droid apps).
final appDeveloperNameProvider =
    Provider.family<String, ({String uid, String fallback})>((ref, k) {
  final dev = ref.watch(developerByUidProvider(k.uid)).valueOrNull;
  final n = dev?.bestName.trim() ?? '';
  return n.isNotEmpty ? n : k.fallback;
});


// ─── Orion Store (public catalog from RookieEnough/Orion-Data) ───────────────

final orionForceRefreshProvider = StateProvider<bool>((ref) => false);

/// The full Orion catalogue (apps with every release stream attached).
final orionCatalogProvider = FutureProvider<OrionCatalogData>((ref) async {
  if (!ref.watch(orionEnabledProvider)) return const OrionCatalogData([], null, 'Off', 0);
  final blocked = ref.watch(blockedTokensProvider); // apps the admin hid
  // a quiet background refresh (after an old copy was shown) reloads this provider
  void refreshed() => ref.invalidateSelf();
  OrionCatalog.onRefreshed = refreshed;
  ref.onDispose(() {
    if (identical(OrionCatalog.onRefreshed, refreshed)) OrionCatalog.onRefreshed = null;
  });
  final force = ref.read(orionForceRefreshProvider);
  if (!force) await ref.read(startupIdleProvider.future);
  final d = await OrionCatalog.load(force: force);
  if (force) ref.read(orionForceRefreshProvider.notifier).state = false;
  if (blocked.isEmpty) return d;
  return OrionCatalogData([
    for (final a in d.apps)
      if (!SourceBlocklist.isBlocked(blocked, source: 'orion', pkg: a.packageName, id: 'orion_${a.id}')) a
  ], d.config, d.source, d.at);
});

/// Orion apps as the store's own [AppModel] (details / install / downloads).
final orionAppsProvider = FutureProvider<List<AppModel>>((ref) async {
  try {
    final d = await ref.watch(orionCatalogProvider.future);
    return [for (final a in d.apps) OrionDatasource.toAppModel(a)];
  } catch (e) {
    debugPrint('orionAppsProvider: $e');
    return const <AppModel>[];
  }
});

/// Orion's storefront (hero, lanes, spotlight, categories, bundles, charts).
final orionStorefrontProvider = Provider<List<OrionCollection>>((ref) {
  final d = ref.watch(orionCatalogProvider).valueOrNull;
  if (d == null) return const [];
  return buildStorefront(d.apps, modules: d.config?.modules ?? const []);
});

/// Apps in a given Orion category (case-insensitive), sorted by name.
final orionByCategoryProvider =
    Provider.family<List<AppModel>, String>((ref, category) {
  final all = ref.watch(orionAppsProvider).valueOrNull ?? const <AppModel>[];
  final want = category.toLowerCase();
  final out = all.where((a) => a.category.toLowerCase() == want).toList();
  out.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return out;
});

