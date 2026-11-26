import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/services/onboarding_gate.dart';
import '../../../../core/state/perf_settings.dart';
import '../../../../theme/palette.dart';
import '../../../../widgets/data_sources_picker.dart';
import '../../../../widgets/store_scaffold.dart';
import '../../../../widgets/tappable.dart';

/// First-run flow: welcome, language, permissions, then a short how-to.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  static const int pageCount = 5;

  final PageController _controller = PageController();
  int _page = 0;
  bool _notifGranted = false;
  bool _batteryGranted = false;
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    _readPermissionStatus();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _readPermissionStatus() async {
    final notif = await Permission.notification.status;
    final battery = await Permission.ignoreBatteryOptimizations.status;
    if (!mounted) return;
    setState(() {
      _notifGranted = notif.isGranted;
      _batteryGranted = battery.isGranted;
    });
  }

  Future<void> _requestNotifications() async {
    PerfSettings.tick();
    final s = await Permission.notification.request();
    if (!mounted) return;
    setState(() => _notifGranted = s.isGranted);
  }

  Future<void> _requestBattery() async {
    PerfSettings.tick();
    final s = await Permission.ignoreBatteryOptimizations.request();
    if (!mounted) return;
    setState(() => _batteryGranted = s.isGranted);
  }

  void _goTo(int i) {
    final target = i < 0 ? 0 : (i >= pageCount ? pageCount - 1 : i);
    _controller.animateToPage(
      target,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _finish() async {
    if (_finishing) return;
    _finishing = true;
    await OnboardingGate.finish();
    if (mounted) context.go('/apps');
  }

  @override
  Widget build(BuildContext context) {
    // `ref.tr` watches the provider too; this keeps the whole flow in sync.
    ref.watch(languageProvider);

    return PopScope(
      canPop: false,
      // System back must not step the PageView backwards: returning from a
      // permission dialog / system settings also fires a pop here, which used
      // to drop the user from Permissions back to Language. Use the visible
      // Back button for intentional navigation.
      onPopInvoked: (_) {},
      child: Scaffold(
        body: StoreBackground(
          child: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: PageView(
                    controller: _controller,
                    onPageChanged: (i) => setState(() => _page = i),
                    children: [
                      _welcomePage(),
                      _languagePage(),
                      _sourcesPage(),
                      _permissionsPage(),
                      _howToPage(),
                    ],
                  ),
                ),
                _bottomControls(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── page 0 ──────────────────────────────────────────────────────────────
  Widget _welcomePage() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: Image.asset(
                'assets/branding/logo.png',
                width: 112,
                height: 112,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              ref.tr('onb_welcome_title'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
                color: Pal.ink,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              ref.tr('onb_welcome_sub'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                height: 1.45,
                color: Pal.sub,
              ),
            ),
            const SizedBox(height: 20),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: Pal.tint,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Pal.line),
              ),
              child: Text(
                ref.tr('tagline'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Pal.accentText,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── page 1 ──────────────────────────────────────────────────────────────
  Widget _languagePage() {
    final current = ref.watch(languageProvider);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _heading(ref.tr('onb_lang_title'), ref.tr('onb_lang_sub')),
          const SizedBox(height: 18),
          for (final l in kLanguages) _languageCard(l, current),
        ],
      ),
    );
  }

  Widget _languageCard(AppLanguage l, String current) {
    final selected = current == l.code;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Tappable(
        radius: BorderRadius.circular(16),
        selected: selected,
        label: '${l.nativeName} (${l.englishName})',
        onTap: () {
          PerfSettings.tick();
          ref.read(languageProvider.notifier).setLanguage(l.code);
        },
        child: Container(
          constraints: const BoxConstraints(minHeight: 72),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: selected ? Pal.tint : Pal.field,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? Pal.accent : Pal.line,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.nativeName,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: Pal.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l.englishName,
                      style: TextStyle(fontSize: 12, color: Pal.sub),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.circle_outlined,
                size: 24,
                color: selected ? Pal.accent : Pal.mute,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── page 2: data sources ────────────────────────────────────────────────
  Widget _sourcesPage() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _heading(
            'Choose your apps',
            'DarkStore apps are always here. You can also add open-source catalogues. Change this any time in Profile.',
          ),
          const SizedBox(height: 18),
          const DataSourcesPicker(),
        ],
      ),
    );
  }

  // ── page 3 ──────────────────────────────────────────────────────────────
  Widget _permissionsPage() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _heading(ref.tr('onb_perm_title'), ref.tr('onb_perm_sub')),
          const SizedBox(height: 18),
          _permissionRow(
            icon: Icons.notifications_none_rounded,
            title: ref.tr('onb_notifications'),
            sub: ref.tr('onb_notifications_sub'),
            label: ref.tr(_notifGranted ? 'onb_allowed' : 'onb_allow'),
            onTap: _notifGranted ? null : _requestNotifications,
          ),
          const SizedBox(height: 12),
          _permissionRow(
            icon: Icons.battery_saver_rounded,
            title: ref.tr('onb_battery'),
            sub: ref.tr('onb_battery_sub'),
            label: ref.tr(_batteryGranted ? 'onb_allowed' : 'onb_allow'),
            onTap: _batteryGranted ? null : _requestBattery,
          ),
          const SizedBox(height: 12),
          _permissionRow(
            icon: Icons.install_mobile_rounded,
            title: ref.tr('onb_install'),
            sub: ref.tr('onb_install_sub'),
            label: ref.tr('onb_open_settings'),
            onTap: () async {
              PerfSettings.tick();
              await openAppSettings();
            },
          ),
        ],
      ),
    );
  }

  Widget _permissionRow({
    required IconData icon,
    required String title,
    required String sub,
    required String label,
    required VoidCallback? onTap,
  }) {
    final done = onTap == null;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
      decoration: BoxDecoration(
        color: Pal.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Pal.line),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration:
                BoxDecoration(color: Pal.tint, shape: BoxShape.circle),
            child: Icon(icon, size: 22, color: Pal.accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Pal.ink,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  sub,
                  style: TextStyle(fontSize: 12, height: 1.3, color: Pal.sub),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Tappable(
            radius: BorderRadius.circular(20),
            minSize: 48,
            label: label,
            onTap: onTap,
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
              decoration: BoxDecoration(
                color: done ? Pal.soft : Pal.field,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: done ? Pal.line : Pal.accent,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (done)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Icon(Icons.check_rounded,
                          size: 14, color: Pal.success),
                    ),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: done ? Pal.sub : Pal.accent,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── page 3 ──────────────────────────────────────────────────────────────
  Widget _howToPage() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _heading(ref.tr('onb_how_title'), ref.tr('onb_how_sub')),
          const SizedBox(height: 18),
          _stepCard(Icons.search_rounded, 'onb_step1', 'onb_step1_sub'),
          const SizedBox(height: 12),
          _stepCard(Icons.download_rounded, 'onb_step2', 'onb_step2_sub'),
          const SizedBox(height: 12),
          _stepCard(Icons.library_books_outlined, 'onb_step3',
              'onb_step3_sub'),
        ],
      ),
    );
  }

  Widget _stepCard(IconData icon, String titleKey, String subKey) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Pal.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Pal.line),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: Pal.tint,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, size: 23, color: Pal.accent),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ref.tr(titleKey),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Pal.ink,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  ref.tr(subKey),
                  style: TextStyle(fontSize: 12, height: 1.35, color: Pal.sub),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── shared pieces ───────────────────────────────────────────────────────
  Widget _heading(String title, String sub) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
            color: Pal.ink,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          sub,
          style: TextStyle(fontSize: 14, height: 1.4, color: Pal.sub),
        ),
      ],
    );
  }

  Widget _bottomControls() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < pageCount; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOut,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: _page == i ? 22 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: _page == i ? Pal.accent : Pal.line,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              if (_page > 0)
                SizedBox(
                  height: 48,
                  child: TextButton(
                    onPressed: () {
                      PerfSettings.tick();
                      _goTo(_page - 1);
                    },
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      shape: const StadiumBorder(),
                    ),
                    child: Text(
                      ref.tr('onb_back'),
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Pal.sub),
                    ),
                  ),
                ),
              const Spacer(),
              if (_page < pageCount - 1) ...[
                SizedBox(
                  height: 48,
                  child: TextButton(
                    onPressed: () {
                      PerfSettings.tick();
                      _finish();
                    },
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      shape: const StadiumBorder(),
                    ),
                    child: Text(
                      ref.tr('onb_skip'),
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Pal.sub),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 48,
                  child: FilledButton(
                    onPressed: () {
                      PerfSettings.tick();
                      _goTo(_page + 1);
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: Pal.accentFill,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 22),
                      shape: const StadiumBorder(),
                    ),
                    child: Text(
                      ref.tr('onb_next'),
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ] else
                Expanded(
                  child: SizedBox(
                    height: 52,
                    child: FilledButton(
                      onPressed: () {
                        PerfSettings.tick();
                        _finish();
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: Pal.accentFill,
                        foregroundColor: Colors.white,
                        shape: const StadiumBorder(),
                      ),
                      child: Text(
                        ref.tr('onb_explore'),
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
