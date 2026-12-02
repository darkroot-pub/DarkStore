import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'theme/app_theme.dart';
import 'navigation/app_router.dart';
import 'widgets/maintenance_screen.dart';
import 'data/models/app_config_models.dart';
import 'core/services/update_service.dart';
import 'core/services/net_service.dart';
import 'core/errors/error_handlers.dart';
import 'widgets/offline_banner.dart';
import 'widgets/guard_warning_host.dart';
import 'core/services/push_service.dart';
import 'core/services/update_topics.dart';
import 'core/state/installed_snapshot.dart';
import 'data/models/app_model.dart';
import 'core/services/chat_push_state.dart';
import 'core/services/auth_service.dart';
import 'core/services/predictive_back_service.dart';
import 'core/session/session_store.dart';
import 'core/cache/cache_store.dart';
import 'core/services/device_guard_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'core/l10n/l10n.dart';
import 'core/services/user_service.dart';
import 'data/supabase/sb.dart';
import 'core/state/settings_providers.dart';
import 'core/state/premium_providers.dart';
import 'core/state/source_settings.dart';
import 'core/catalog/blocklist.dart';
import 'core/catalog/ingest_gate.dart';
import 'core/services/crash_reporter.dart';
import 'core/utils/providers.dart';
import 'core/services/app_prefs.dart';
import 'core/services/deep_link_service.dart';
import 'core/services/notification_router.dart';
import 'core/services/suspension_gate.dart';
import 'core/services/ads_service.dart';
import 'data/models/app_ads_config.dart';
import 'core/services/event_service.dart';
import 'widgets/event_popup.dart';
import 'core/services/agreement_gate.dart';
import 'core/services/onboarding_gate.dart';
import 'widgets/update_dialog.dart';
import 'theme/palette.dart';
import 'boot/boot_gate.dart';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  await PushService.handleBackground(message);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  IngestGate.start(); // watch real frame times from the very first frame (see core/catalog/ingest_gate.dart)
  installGlobalErrorHandlers();

  // Full screen: the app draws behind the status bar and the navigation bar (both see-through).
  // Screens already keep their content clear of the bars through SafeArea / MediaQuery padding.
  // Settings > Look & feel > "Hide system bars" goes further (see PerfSettings.fullScreen).
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarContrastEnforced: false,
    systemNavigationBarIconBrightness: Brightness.dark,
  ));

  // The opening animation is on screen at once; everything heavy happens in
  // _boot() behind it (see BootGate).
  runApp(BootGate(
    boot: _boot,
    builder: _buildApp,
    onShown: () => unawaited(_backgroundInit()),
  ));
}

/// Everything that used to run before the first frame.
Future<List<String>> _boot() async {
  // Everything below only needs the phone's own storage, so it starts AT ONCE and
  // overlaps with the Firebase / Supabase set-up (before, it all ran one after the
  // other: the start-up time was the SUM of every step, now it is the longest chain).
  final local = Future.wait<String>([
    L10n.loadSavedLanguage(),
    AppPrefs.instance.themeMode(),
    PremiumThemeNotifier.load(),
    SourceSettings.load(),
    // the last app list / banners are ready before the first frame
    CacheStore.init()
        .then((_) => CacheStore.warm(['live_apps', 'live_banners', 'live_collections']))
        .then((_) => ''),
    // First-run guide flag. Kept last so boot[0..2] stay language/theme/premium.
    OnboardingGate.load().then((_) => ''),
    // Apps the admin hid from the Orion / F-Droid sections (the last list this phone saw).
    SourceBlocklist.loadCached(),
  ]);
  local.ignore(); // an early failure below must not also raise this one unhandled
  // The saved-login snapshot is plain local storage too: read it while Firebase starts.
  final session = SessionStore.init();
  session.ignore();

  await Firebase.initializeApp();
  FirebaseDatabase.instance.databaseURL =
      'https://dark-store-6836d-default-rtdb.asia-southeast1.firebasedatabase.app';

  // Initialize predictive back gesture service
  unawaited(PredictiveBackService.init());
  // Firebase Realtime Database is only used for the store's own update check
  // (DarkStoreUpdate) and the notifier URL; everything else is in Supabase.
  try {
    FirebaseDatabase.instance.setPersistenceEnabled(true);
  } catch (_) {}

  // Data layer (login stays on Firebase; its ID token is sent to Supabase) and the
  // saved login snapshot: both read local state only, so they run side by side.
  await Future.wait<void>([
    () async {
      try {
        await Sb.init();
      } catch (e) {
        debugPrint('Supabase init failed: $e');
      }
    }(),
    session, // saved snapshot first, so Firebase's answer can be compared with it
  ]);
  SessionStore.startConfirming(); // Firebase confirms the saved login in the background
  AuthService.trackSession();
  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
  PushService.onOpen = NotificationRouter.handle;
  NotificationRouter.init();

  // (decoded-image memory is set by PerfSettings: Lite / Balanced / Boost)
  return await local;
}

Widget _buildApp(List<String> boot) {
  return ProviderScope(
    overrides: [
      initialLanguageProvider.overrideWithValue(boot[0]),
      initialThemeKeyProvider.overrideWithValue(boot[1]),
      initialPremiumThemeProvider.overrideWithValue(boot[2]),
    ],
    child: const DarkStoreApp(),
  );
}

Future<void> _backgroundInit() async {
  // Let Home draw its first frames before the network / platform-channel work starts.
  await SchedulerBinding.instance.endOfFrame;
  await Future<void>.delayed(const Duration(milliseconds: 350));
  Net.start();
  // crash / low-memory reporting (see core/services/crash_reporter.dart)
  unawaited(CrashReporter.instance.init());
  appRouter.routeInformationProvider.addListener(() {
    CrashReporter.instance.screen = appRouter.routeInformationProvider.value.uri.toString();
  });
  // Firebase's own answer about the saved login (usually a few ms). Nothing
  // else is converted or restored any more: the old Kotlin session is gone.
  try {
    await SessionStore.ready.timeout(const Duration(seconds: 4));
  } catch (_) {}
  // Runs in parallel with Home; the router reacts when the answer arrives.
  unawaited(SuspensionGate.check());
  try {
    // Providers that need auth wait for it themselves; on a normal launch the
    // saved user is already there and this returns immediately.
    await AuthService().ensureSignedIn();
  } catch (_) {}
  try {
    final user = AuthService().currentUser;
    if (user != null && !user.isAnonymous) {
      // May hit a cold backend – must never block the UI.
      unawaited(DeviceGuardService.instance.register().then((res) {
        if (res['suspended'] == true) SuspensionGate.set(true);
      }));
    }
  } catch (_) {}
  try {
    final u = AuthService().currentUser;
    if (u != null && !u.isAnonymous) {
      final cr = Sb.rows(await Sb.c
          .from('app_config')
          .select('value')
          .eq('key', 'adsConfig')
          .limit(1));
      final v = cr.isEmpty ? null : cr.first['value'];
      final c = AdsGlobalConfig.fromMap(v is Map ? v : const {});
      if (c.enabled) {
        unawaited(AdsService.instance.ensureInit(gameId: c.gameId, placementId: c.placementId, testMode: c.testMode));
      }
    }
  } catch (_) {}
  try {
    await PushService.init();
  } catch (e) {
    debugPrint('PushService.init: $e');
  }
}

class DarkStoreApp extends ConsumerStatefulWidget {
  const DarkStoreApp({super.key});
  @override
  ConsumerState<DarkStoreApp> createState() => _DarkStoreAppState();
}

class _DarkStoreAppState extends ConsumerState<DarkStoreApp>
    with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Chat pushes are only hidden while the app is really on screen.
    ChatPushState.appInForeground = state == AppLifecycleState.resumed;
    // Coming back to the app: keep the saved FCM token fresh.
    if (state == AppLifecycleState.resumed) {
      // back from the Android installer: files are "ready" again (installed state comes from Android)
      ref.read(downloadRepositoryProvider).settleAllInstalls();
      // A chat that is open already shows its messages: clear its notification.
      unawaited(PushService.cancelChat(ChatPushState.activeChatId));
      unawaited(PushService.syncToken());
      unawaited(_syncUpdateTopics());
      // Admin pushed a new version while the app was in the background: ask again (max every 5 min).
      final ctx = rootNavigatorKey.currentContext;
      if (ctx != null && DateTime.now().difference(_lastUpdateCheck) > const Duration(minutes: 5)) {
        _lastUpdateCheck = DateTime.now();
        unawaited(_maybeShowUpdate(ctx));
      }
    }
  }

  @override
  void dispose() {
    _maintTimer?.cancel();
    _topicTimer?.cancel();
    _authSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // ref.listen in build() has no fireImmediately (Riverpod 2.x): arm once from the value we already have;
    // the listener in build() re-arms when the config changes or finishes loading.
    _armMaintenance(ref.read(maintenanceProvider).valueOrNull);
    _authSub =FirebaseAuth.instance.authStateChanges().listen((u) {
      if (u == null || u.isAnonymous) {
        AgreementGate.reset();
      } else {
        unawaited(AgreementGate.run()); // just signed in / signed up
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      DeepLinkService.instance.attach(appRouter);
      _bootstrapDialogs();
    });
    // Update pushes go to one topic per app: subscribe to the apps installed on this phone. Delayed so the
    // phone-wide package scan never competes with start-up.
    _topicTimer = Timer(const Duration(seconds: 25), () => unawaited(_syncUpdateTopics()));
  }

  /// Subscribes this phone to the update topic of every DarkStore app it has installed (see [UpdateTopics]).
  Future<void> _syncUpdateTopics() async {
    try {
      final installed = await ref.read(installedSnapshotProvider.future);
      final apps = await ref.read(appsProvider.future);
      final mine = <String>[
        for (final AppModel a in apps)
          if (!a.isFdroid && !a.isOrion && a.packageName.isNotEmpty && installed.containsKey(a.packageName))
            a.packageName,
      ];
      await UpdateTopics.sync(mine, enabled: await AppPrefs.instance.notifyUpdates());
    } catch (e) {
      debugPrint('update topics: $e');
    }
  }

  Future<void> _bootstrapDialogs() async {
    // Start the event lookup right away; it never delays the app.
    final eventFuture = EventService.instance.fetchOpenEvent();
    // Wait until the splash has handed over AND the first-run guide is done.
    // Onboarding can take a while (language + permissions + tour), so dialogs
    // must not appear on top of it after a fixed timeout.
    for (var i = 0; i < 600; i++) {
      final loc = appRouter.routeInformationProvider.value.uri.path;
      if (OnboardingGate.completed.value &&
          loc != '/splash' &&
          loc != '/' &&
          loc != '/onboarding') {
        break;
      }
      await Future.delayed(const Duration(milliseconds: 100));
    }
    // If the user is still on a pre-content screen after the wait, do not
    // force dialogs over the guide/login — retry on the next launch instead.
    final gated = const {'/', '/splash', '/onboarding', '/login'};
    if (gated.contains(appRouter.routeInformationProvider.value.uri.path) ||
        !OnboardingGate.completed.value) {
      return;
    }
    await Future.delayed(const Duration(milliseconds: 250));
    final ctx = rootNavigatorKey.currentContext;
    if (ctx == null || !ctx.mounted) return;

    // The Terms & Community Agreement is asked right AFTER sign-in / sign-up (see AgreementGate).
    await AgreementGate.run();

    await _maybeShowUpdate(ctx);

    // Launch event (photo/video). No open event → app just opens normally.
    final event = await eventFuture;
    final ctx2 = rootNavigatorKey.currentContext;
    if (event != null && ctx2 != null && ctx2.mounted) {
      await showEventPopup(ctx2, event);
    }
  }

  Future<void> _maybeShowUpdate(BuildContext ctx) async {
    final updates = UpdateService();
    final remote = await updates.fetchRemote();
    if (remote == null) return;
    final needed = await updates.isUpdateNeeded(remote);
    if (!needed || !ctx.mounted) return;
    // below the admin's minimum version = cannot be skipped, even if "force" is off
    final cfg = remote.withForce(remote.forceUpdate || await updates.isBelowMinimum(remote));
    if (await updates.isSnoozed(cfg) || !ctx.mounted) return;
    if (_updateOpen) return;
    _updateOpen = true;
    await showDialog<void>(
      context: ctx,
      barrierDismissible: !cfg.forceUpdate,
      builder: (_) => UpdateDialog(cfg: cfg),
    );
    _updateOpen = false;
    // "Later": do not ask again for the number of hours the admin chose
    if (!cfg.forceUpdate) unawaited(updates.snooze(cfg));
  }

  bool _updateOpen = false;
  StreamSubscription<User?>? _authSub;
  String _themeSig = '';
  ThemeData? _lightTheme;
  ThemeData? _darkTheme;
  String _chromeSig = '';
  // Maintenance: one timer for the next moment it starts, ends or warns (no polling).
  Timer? _maintTimer;
  Timer? _topicTimer;
  DateTime _lastUpdateCheck = DateTime.now();

  /// One timer for the next moment maintenance starts, ends or its warning begins.
  void _armMaintenance(MaintenanceConfig? c) {
    _maintTimer?.cancel();
    _maintTimer = null;
    final now = DateTime.now();
    final next = c?.nextChange(now);
    if (next == null) return;
    // Timers longer than a day are re-checked, so a clock change or a sleeping phone cannot skip it.
    var wait = next.difference(now) + const Duration(milliseconds: 400);
    if (wait > const Duration(hours: 6)) wait = const Duration(hours: 6);
    _maintTimer = Timer(wait, () {
      if (!mounted) return;
      setState(() {});
      _armMaintenance(ref.read(maintenanceProvider).valueOrNull);
    });
  }

  @override
  Widget build(BuildContext context) {
    // Keep the user's RTDB profile record in sync after every sign-in.
    ref.listen<AsyncValue<User?>>(authStateProvider, (_, next) {
      final u = next.valueOrNull;
      if (u != null && !u.isAnonymous) {
        UserService.instance.ensureRecord(u).catchError((Object e) {
          debugPrint('ensureRecord failed: $e');
        }).whenComplete(() => PushService.syncToken(force: true));
      }
    });

    final themeKey = ref.watch(themeKeyProvider);
    final mode = ref.watch(themeModeProvider);
    ref.listen<AsyncValue<bool>>(suspendedProvider, (_, n) {
      if (n.hasValue) SuspensionGate.set(n.value == true);
    });
    final maintenance = ref.watch(maintenanceProvider).valueOrNull;
    ref.listen<AsyncValue<MaintenanceConfig>>(
      maintenanceProvider,
      (_, n) => _armMaintenance(n.valueOrNull),
    );
    final isPremium = ref.watch(isPremiumProvider);
    final premiumTheme = ref.watch(premiumThemeProvider);
    Pal.accentId = isPremium ? premiumTheme : '';
    // Building a ThemeData is not free: only rebuild it when the choice really changed.
    final sig = '$themeKey|${Pal.accentId}';
    if (sig != _themeSig) {
      _themeSig = sig;
      // One builder for every mode (see AppTheme): both themes are made from the same palette
      // sets the screens read through Pal, so nothing depends on a flag that is still stale here.
      _lightTheme = AppTheme.build(brightness: Brightness.light, accentId: Pal.accentId);
      _darkTheme = AppTheme.build(
        brightness: Brightness.dark,
        amoled: themeKey == 'amoled',
        accentId: Pal.accentId,
      );
    }
    final lightTheme = _lightTheme!;
    final darkTheme = _darkTheme!;

    return MaterialApp.router(
      themeMode: mode,
      title: 'DarkStore',
      debugShowCheckedModeBanner: false,
      theme: lightTheme,
      darkTheme: darkTheme,
      routerConfig: appRouter,
      builder: (context, child) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        Pal.dark = isDark;
        Pal.amoled = isDark && themeKey == 'amoled';
        final chrome = '$isDark';
        if (chrome != _chromeSig) {
          _chromeSig = chrome;
          SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
            systemNavigationBarColor: Colors.transparent,
            systemNavigationBarDividerColor: Colors.transparent,
            systemNavigationBarContrastEnforced: false,
            systemNavigationBarIconBrightness:
                isDark ? Brightness.light : Brightness.dark,
          ));
        }
        // Maintenance page for EVERYONE, admins included (the admin app is not affected).
        // The page leaves by itself at the end time; the router is rebuilt at the same address.
        if (maintenance != null && maintenance.activeAt(DateTime.now())) {
          return MaintenanceScreen(cfg: maintenance);
        }
        // Re-key so every widget re-reads the palette when it changes.
        final page = GuardWarningHost(
          child: NetShell(
            child: KeyedSubtree(
              key: ValueKey('${isDark}_${Pal.amoled}_${Pal.accentId}'),
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        );
        return page;
      },
    );
  }
}
