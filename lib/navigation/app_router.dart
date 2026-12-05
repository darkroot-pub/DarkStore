import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:go_router/go_router.dart';
import '../core/l10n/l10n.dart';
import '../core/session/session_store.dart';
import '../core/services/suspension_gate.dart';
import '../core/services/onboarding_gate.dart';
import '../core/ui/chrome_controller.dart';
import '../core/state/nav_ui_provider.dart';
import '../data/models/nav_ui_config.dart';
import '../core/utils/providers.dart';
import '../features/home/presentation/screens/home_screen.dart';
import '../features/orion/presentation/screens/orion_store_screen.dart';
import '../features/explore/presentation/screens/explore_screen.dart';
import '../features/search/presentation/screens/search_screen.dart';
import '../features/app_details/presentation/screens/app_details_screen.dart';
import '../features/library/presentation/screens/library_screen.dart';
import '../features/chat/presentation/screens/chat_screen.dart';
import '../features/chat/presentation/screens/conversation_screen.dart';
import '../features/sites/presentation/screens/my_sites_screen.dart';
import '../features/sites/presentation/screens/site_detail_screen.dart';
import '../features/sites/presentation/screens/site_preview_screen.dart';
import '../features/sites/presentation/screens/site_submit_screen.dart';
import '../features/sites/presentation/screens/sites_screen.dart';
import '../features/sites/data/site_model.dart';
import '../features/profile/presentation/screens/profile_screen.dart';
import '../features/settings/presentation/screens/settings_screen.dart';
import '../features/notifications/presentation/screens/notifications_screen.dart';
import '../features/splash/splash_screen.dart';
import '../features/onboarding/presentation/screens/onboarding_screen.dart';
import '../features/referral/presentation/screens/referral_screen.dart';
import '../features/developer/presentation/screens/developer_profile_screen.dart';
import '../features/submit/presentation/screens/submit_app_screen.dart';
import '../features/submit/presentation/screens/security_report_screen.dart';
import '../features/collections/presentation/screens/collection_screen.dart';
import '../features/auth/presentation/screens/auth_screen.dart';
import '../features/auth/presentation/screens/suspension_screen.dart';
import '../theme/palette.dart';
import '../widgets/tappable.dart';
import '../features/help/presentation/screens/help_screen.dart';
import '../features/auction/presentation/screens/auction_screen.dart';
import '../features/wishlist/presentation/screens/wishlist_screen.dart';
import '../features/developer_panel/presentation/screens/developer_panel_screen.dart';
import '../features/publish_guide/presentation/screens/publish_guide_screen.dart';


final rootNavigatorKey = GlobalKey<NavigatorState>();

/// Re-runs the router redirect whenever the sign-in state changes.
class _AuthRefresh extends ChangeNotifier {
  _AuthRefresh() {
    _sub = FirebaseAuth.instance.authStateChanges().listen((_) => notifyListeners());
    SessionStore.changed.addListener(notifyListeners);
    SuspensionGate.suspended.addListener(notifyListeners);
    OnboardingGate.completed.addListener(notifyListeners);
  }
  late final StreamSubscription<User?> _sub;
  @override
  void dispose() {
    SessionStore.changed.removeListener(notifyListeners);
    SuspensionGate.suspended.removeListener(notifyListeners);
    OnboardingGate.completed.removeListener(notifyListeners);
    _sub.cancel();
    super.dispose();
  }
}

/// Which tab of the indexed shell is on screen.
///
/// Flutter builds *all* branches of an `IndexedStack` (offstage ones are not
/// painted, but they are still built). Heavy screens read this and skip their
/// expensive provider watches until the user really opens them — that is what
/// kept the whole F-Droid/Orion catalogues loading during the first frames.
class ActiveBranch extends InheritedWidget {
  final int index;
  const ActiveBranch({
    super.key,
    required this.index,
    required super.child,
  });

  static int of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ActiveBranch>()?.index ?? 1;

  static bool isActive(BuildContext context, int index) => of(context) == index;

  @override
  bool updateShouldNotify(ActiveBranch old) => old.index != index;
}

final appRouter = GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: '/splash',
  refreshListenable: _AuthRefresh(),
  // Same rule as the old Kotlin app: no real account -> login page first.
  // (Anonymous Firebase users only exist so public data can be read.)
  redirect: (context, state) {
    final loc = state.matchedLocation;
    if (loc == '/splash') return null; // splash decides how to open
    // First run: show the language / permission / how-to guide before login.
    // Returning null on /onboarding is essential: the generic login redirect
    // below would otherwise bounce back and GoRouter reports a redirect loop.
    if (!OnboardingGate.completed.value) {
      return loc == '/onboarding' ? null : '/onboarding';
    }
    // Before Firebase has answered, the saved snapshot of the last signed-in user
    // decides (optimistic: open Home at once). Firebase then confirms or corrects it.
    final loggedIn = SessionStore.isLoggedIn;
    if (loc == '/onboarding') {
      return loggedIn ? '/apps' : '/login';
    }
    if (!loggedIn) return loc == '/login' ? null : '/login';
    // Suspended account: nothing but the dedicated page. Lifted -> back to the app.
    final sus = SuspensionGate.suspended.value;
    if (sus && loc != '/suspended') return '/suspended';
    if (!sus && loc == '/suspended') return '/apps';
    if (loc == '/login') return '/apps';
    return null;
  },
  routes: [
    GoRoute(
      path: '/splash',
      builder: (_, __) => const SplashScreen(),
    ),
    GoRoute(
      path: '/onboarding',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, __) => const OnboardingScreen(),
    ),
    GoRoute(
      path: '/login',
      builder: (_, __) => const AuthScreen(),
    ),
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) {
        return _ScaffoldWithNav(navigationShell: navigationShell);
      },
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/games',
              builder: (_, __) => const ExploreScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/apps',
              builder: (_, __) => const HomeScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/library',
              builder: (_, __) => const LibraryScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/sites',
              builder: (_, __) => const SitesScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/profile',
              builder: (_, __) => const ProfileScreen(),
            ),
          ],
        ),
      ],
    ),
    // Messages now live in the Profile page, so Chat is a normal page on top of the tabs.
    GoRoute(
      path: '/chat',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, __) => const _BackSafe(child: ChatScreen(standalone: true)),
    ),
    GoRoute(
      path: '/site/:id',
      parentNavigatorKey: rootNavigatorKey,
      builder: (c, s) => _BackSafe(
        child: SiteDetailScreen(
          siteId: s.pathParameters['id']!,
          initial: s.extra is SiteModel ? s.extra as SiteModel : null,
        ),
      ),
    ),
    GoRoute(
      path: '/site/:id/preview',
      parentNavigatorKey: rootNavigatorKey,
      builder: (c, s) => SitePreviewScreen(
        siteId: s.pathParameters['id']!,
        initial: s.extra is SiteModel ? s.extra as SiteModel : null,
      ),
    ),
    GoRoute(
      path: '/site-submit',
      parentNavigatorKey: rootNavigatorKey,
      builder: (c, s) => _BackSafe(
        child: SiteSubmitScreen(editing: s.extra is SiteModel ? s.extra as SiteModel : null),
      ),
    ),
    GoRoute(
      path: '/my-sites',
      parentNavigatorKey: rootNavigatorKey,
      builder: (c, s) => const _BackSafe(child: MySitesScreen()),
    ),
    GoRoute(
      path: '/search',
      parentNavigatorKey: rootNavigatorKey,
      builder: (c, s) => _BackSafe(
          child: SearchScreen(initialQuery: s.uri.queryParameters['q'])),
    ),
    GoRoute(
      path: '/app/:id',
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (context, state) => CustomTransitionPage<void>(
        key: state.pageKey,
        child: _BackSafe(
          child: AppDetailsScreen(
            appId: state.pathParameters['id']!,
            // Shared icon hand-off from storefront cards.
            heroTag: state.extra is String ? state.extra as String : null,
          ),
        ),
        transitionDuration: const Duration(milliseconds: 420),
        reverseTransitionDuration: const Duration(milliseconds: 340),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, .055),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            ),
          );
        },
      ),
    ),
    GoRoute(
      path: '/orion',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, state) => _BackSafe(
        child: OrionStoreScreen(
          initialCategory: state.uri.queryParameters['category'],
          initialUpdates: state.uri.queryParameters['updates'] == '1',
        ),
      ),
    ),
    GoRoute(
      path: '/settings',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, __) => const _BackSafe(child: SettingsScreen()),
    ),
    GoRoute(
      path: '/notifications',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, __) => const _BackSafe(child: NotificationsScreen()),
    ),
    GoRoute(
      path: '/developer/:uid',
      parentNavigatorKey: rootNavigatorKey,
      builder: (c, s) =>
          _BackSafe(child: DeveloperProfileScreen(uid: s.pathParameters['uid']!)),
    ),
    GoRoute(
      path: '/collection/:id',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, s) => _BackSafe(
          child: CollectionScreen(collectionId: s.pathParameters['id']!)),
    ),
    GoRoute(
      path: '/wishlist',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, __) => const _BackSafe(child: WishlistScreen()),
    ),
    GoRoute(
      path: '/developer-panel',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, s) => _BackSafe(child: DeveloperPanelScreen(tab: s.uri.queryParameters['tab'])),
    ),
    GoRoute(
      path: '/auction',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, __) => const _BackSafe(child: AuctionScreen()),
    ),
    GoRoute(
      path: '/publish-guide',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, __) => const _BackSafe(child: PublishGuideScreen()),
    ),
    GoRoute(
      path: '/submit',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, s) => _BackSafe(
          child: SubmitAppScreen(
              updateAppId: s.uri.queryParameters['update'],
              editOnly: s.uri.queryParameters['mode'] == 'edit')),
    ),
    GoRoute(
      path: '/security/:id',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, s) => _BackSafe(
          child: SecurityReportScreen(submissionId: s.pathParameters['id']!)),
    ),
    GoRoute(
      path: '/help',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, __) => const _BackSafe(child: HelpScreen()),
    ),
    GoRoute(
      path: '/suspended',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, __) => const SuspensionScreen(),
    ),

    GoRoute(
      path: '/referral',
      parentNavigatorKey: rootNavigatorKey,
      builder: (_, __) => const _BackSafe(child: ReferralScreen()),
    ),
    GoRoute(
      path: '/conversation/:chatId',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) {
        final chatId = state.pathParameters['chatId']!;
        final q = state.uri.queryParameters;
        return _BackSafe(
          child: ConversationScreen(
            chatId: chatId,
            otherUid: q['uid'] ?? '',
            otherName: q['name'] ?? 'User',
            otherPhoto: q['photo'] ?? '',
          ),
        );
      },
    ),
  ],
);

/// Full-screen pages: when there is nothing to go back to (opened from a
/// shared link) the system back button lands on the Apps home, not outside the app.
class _BackSafe extends StatelessWidget {
  final Widget child;
  const _BackSafe({required this.child});

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: context.canPop(),
      onPopInvokedWithResult: (didPop, _) {
        // Only when THIS wrapper blocked the pop (nothing to go back to). A page
        // with its own back handling (Settings: category -> hub) also makes
        // didPop false; before, that sent the user all the way out.
        if (!didPop && !context.canPop()) context.go('/apps');
      },
      child: child,
    );
  }
}

class _ScaffoldWithNav extends ConsumerWidget {
  final StatefulNavigationShell navigationShell;
  const _ScaffoldWithNav({required this.navigationShell});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final idx = navigationShell.currentIndex;
    final unread = ref.watch(unreadChatCountProvider);
    // Festival / event look set from the admin panel; outside its window = the built-in bar.
    final navCfg = ref.watch(navUiProvider).valueOrNull ?? const NavUiConfig();
    final cfg = navCfg.activeNow ? navCfg : const NavUiConfig();

    // ONE back policy for the whole tab shell (pages pushed on top of it,
    // dialogs and sheets are separate routes and pop first, as usual):
    //   other tab  -> Home
    //   Home       -> "press back again to exit" (2 s), then close the app
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (idx != _kHomeTab) {
          Chrome.showNav();
          navigationShell.goBranch(_kHomeTab);
          return;
        }
        final now = DateTime.now();
        if (_lastBack != null &&
            now.difference(_lastBack!) < const Duration(seconds: 2)) {
          SystemNavigator.pop();
          return;
        }
        _lastBack = now;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            content: Text(tr('back_again')),
            duration: const Duration(seconds: 2),
          ));
      },
      child: Scaffold(
      extendBody: true,
      body: NotificationListener<ScrollNotification>(
        // Every tab hides the bar on scroll.
        onNotification: (n) => Chrome.onScroll(n),
        // Offstage branches are still built by IndexedStack. This lets them
        // skip provider watches until the user actually opens the tab.
        child: ActiveBranch(index: idx, child: navigationShell),
      ),
      bottomNavigationBar: ValueListenableBuilder<bool>(
        valueListenable: Chrome.navVisible,
        builder: (_, visible, child) => IgnorePointer(
          ignoring: !visible,
          child: AnimatedSlide(
            offset: visible ? Offset.zero : const Offset(0, 1.5),
            duration: const Duration(milliseconds: 260),
            curve: visible ? Curves.easeOutCubic : Curves.easeInCubic,
            child: AnimatedOpacity(
              opacity: visible ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: child,
            ),
          ),
        ),
        child: SafeArea(
        minimum: cfg.docked
            ? EdgeInsets.zero
            : EdgeInsets.fromLTRB(cfg.sideMargin, 0, cfg.sideMargin, 8),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              height: cfg.height,
              decoration: BoxDecoration(
                color: cfg.barColor2 == null ? (cfg.barColor ?? Pal.surface) : null,
                gradient: cfg.barColor2 == null
                    ? null
                    : LinearGradient(colors: [cfg.barColor ?? Pal.surface, cfg.barColor2!]),
                borderRadius: cfg.docked
                    ? BorderRadius.vertical(top: Radius.circular(cfg.radius))
                    : BorderRadius.circular(cfg.radius),
                border: cfg.borderWidth > 0
                    ? Border.all(color: cfg.borderColor ?? Pal.accent, width: cfg.borderWidth)
                    : null,
                boxShadow: cfg.shadow
                    ? [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.10),
                          blurRadius: 20,
                          offset: const Offset(0, 6),
                        ),
                      ]
                    : null,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _navItem(0, idx, Icons.sports_esports_outlined,
                      Icons.sports_esports, cfg.labelFor(0, ref.tr('nav_Games')), cfg),
                  _navItem(1, idx, Icons.home_outlined, Icons.home_rounded,
                      cfg.labelFor(1, ref.tr('nav_Apps')), cfg),
                  _navItem(2, idx, Icons.library_books_outlined,
                      Icons.library_books, cfg.labelFor(2, ref.tr('nav_Library')), cfg),
                  _navItem(3, idx, Icons.public_outlined, Icons.public,
                      cfg.labelFor(3, ref.tr('nav_Sites')), cfg),
                  // Unread messages now show on Profile, where Chat lives.
                  _navItem(4, idx, Icons.person_outline, Icons.person,
                      cfg.labelFor(4, ref.tr('nav_Profile')), cfg,
                      badge: unread),
                ],
              ),
            ),
            if (cfg.emoji.isNotEmpty)
              Positioned(
                top: -14,
                left: cfg.emojiPosition == 'left' ? 18 : (cfg.emojiPosition == 'center' ? 0 : null),
                right: cfg.emojiPosition == 'right' ? 18 : (cfg.emojiPosition == 'center' ? 0 : null),
                child: ExcludeSemantics(
                  child: IgnorePointer(
                    child: Text(cfg.emoji,
                        textAlign: TextAlign.center, style: const TextStyle(fontSize: 22)),
                  ),
                ),
              ),
          ],
        ),
        ),
      ),
      ),
    );
  }

  Widget _navItem(
    int index,
    int selected,
    IconData icon,
    IconData activeIcon,
    String label,
    NavUiConfig cfg, {
    int badge = 0,
  }) {
    final sel = index == selected;
    final pill = cfg.pillColor ?? Pal.accent;
    final withPill = cfg.indicator == 'pill';
    // without a filled pill the selected icon itself takes the highlight colour
    final iconSel = cfg.selIconColor ?? (withPill ? Colors.white : pill);
    final showLabel = cfg.labelMode == 'always' || (cfg.labelMode == 'selected' && sel);
    return Expanded(
      child: Tappable(
        radius: BorderRadius.circular(16), selected: sel,
        onTap: () {
          Chrome.showNav();
          // Re-tapping the current tab scrolls it back to the top.
          if (index == selected) Chrome.scrollTop(index);
          navigationShell.goBranch(
            index,
            initialLocation: index == selected,
          );
        },
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
              decoration: BoxDecoration(
                color: sel && withPill ? pill : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Badge(
                isLabelVisible: badge > 0,
                label: Text(badge > 99 ? '99+' : '$badge'),
                child: Icon(
                  sel ? activeIcon : icon,
                  size: cfg.iconSize,
                  color: sel ? iconSel : (cfg.iconColor ?? Pal.mute),
                ),
              ),
            ),
            if (showLabel) ...[
              const SizedBox(height: 1),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                  color: sel ? (cfg.selLabelColor ?? pill) : (cfg.labelColor ?? Pal.mute),
                ),
              ),
            ],
            if (cfg.indicator == 'line')
              Container(
                margin: const EdgeInsets.only(top: 3),
                width: 18,
                height: 3,
                decoration: BoxDecoration(
                  color: sel ? pill : Colors.transparent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
          ],
        ),
      ),
    );
  }
}


/// Index of the Home tab in the bottom bar (Games, Apps, Library, Websites, Profile).
const int _kHomeTab = 1;
DateTime? _lastBack;
