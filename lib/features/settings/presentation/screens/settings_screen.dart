import 'package:device_info_plus/device_info_plus.dart';
import '../../../../core/utils/safe_back.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../../auth/presentation/screens/email_verification_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../data/datasources/fdroid_datasource.dart';
import '../../../../core/services/app_prefs.dart';
import '../../../../core/services/push_service.dart';
import '../../../../core/state/perf_settings.dart';
import '../../../../core/state/source_settings.dart';
import '../../../../core/catalog/catalog_providers.dart';
import '../../../../widgets/source_logo.dart';
import '../../../../core/state/premium_providers.dart';
import '../../../../core/utils/image_cache.dart';
import '../../../../features/orion/presentation/widgets/orion_motion.dart' show SpringTap, orionBlob, orionTonal;
import '../../../../core/state/settings_providers.dart';
import '../../../../core/utils/providers.dart';
import '../../../../widgets/policy_dialog.dart';
import '../../../../widgets/report_app_sheet.dart';
import '../../../../widgets/store_scaffold.dart';
import '../../../../theme/palette.dart';
import '../../../premium/presentation/widgets/premium_card.dart';
import '../../../../widgets/tappable.dart';
import '../../../../core/errors/app_error.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});
  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen>
    with SingleTickerProviderStateMixin {
  bool _notifyNew = true;
  bool _notifyUpd = true;
  bool _notifyAnn = true;
  bool _notifySub = true;
  bool _notifyChat = true;
  bool _wifiOnly = false;
  bool _fdBusy = false;
  FdroidMeta? _fdMeta;
  bool _autoInstall = true;
  bool _loaded = false;
  bool _notifAllowed = true;
  bool _batteryFree = false;
  int _cacheBytes = 0;
  String _version = '';
  int _imgCleared = 0;
  int _imgBytes = 0;
  int _imgFiles = 0;

  /// Orion-style container transform: the tapped card grows into its page.
  late final AnimationController _t;
  String? _openCat;
  Rect? _fromRect;
  final GlobalKey _stackKey = GlobalKey();
  final Map<String, GlobalKey> _cardKeys = {
    for (final c in _SettingsScreenState._cats) c.id: GlobalKey()
  };

  @override
  void initState() {
    super.initState();
    _t = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
    _load().catchError((Object e) => debugPrint('settings load: $e'));
    FdroidDatasource.readMeta().then((m) {
      if (mounted) setState(() => _fdMeta = m);
    });
    _loadImgUsage();
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  /// Size of the picture cache on this phone (disk) and what is kept decoded in memory.
  Future<void> _loadImgUsage() async {
    final u = await ImageDisk.usage();
    if (mounted) {
      setState(() {
        _imgBytes = u.$1;
        _imgFiles = u.$2;
      });
    }
  }

  Future<void> _sendTestNotification() async {
    final ok = await PushService.showTestNotification();
    var allowed = _notifAllowed;
    try {
      allowed = await Permission.notification.isGranted;
    } catch (_) {}
    if (!mounted) return;
    setState(() => _notifAllowed = allowed);
    _toast(ok ? ref.tr('n_test_ok') : ref.tr('blocked_s'));
  }

  Future<void> _load() async {
    final p = AppPrefs.instance;
    final n = await p.notifyNewApps();
    final u = await p.notifyUpdates();
    final a = await p.notifyAnnouncements();
    final s = await p.notifySubmissions();
    final c = await p.notifyChat();
    final w = await p.wifiOnly();
    final ai = await p.autoInstall();
    final info = await PackageInfo.fromPlatform();
    final size = await ref.read(downloadRepositoryProvider).cacheSizeBytes();
    var allowed = true;
    var battery = false;
    try {
      allowed = await Permission.notification.isGranted;
      battery = await Permission.ignoreBatteryOptimizations.isGranted;
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _notifyNew = n;
      _notifyUpd = u;
      _notifyAnn = a;
      _notifySub = s;
      _notifyChat = c;
      _wifiOnly = w;
      _autoInstall = ai;
      _cacheBytes = size;
      _notifAllowed = allowed;
      _batteryFree = battery;
      _version = '${info.version} (${info.buildNumber})';
      _loaded = true;
    });
  }

  String _fmtBytes(int b) {
    if (b < 1024) return '$b B';
    if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(1)} KB';
    return '${(b / 1024 / 1024).toStringAsFixed(1)} MB';
  }

  String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'just now';
    if (d.inHours < 1) return '${d.inMinutes} min ago';
    if (d.inDays < 1) return '${d.inHours} h ago';
    return '${d.inDays} d ago';
  }

  /// Re-downloads the F-Droid + IzzyOnDroid catalogues right now.
  Future<void> _refreshCatalogue() async {
    if (_fdBusy) return;
    setState(() => _fdBusy = true);
    try {
      final apps = await FdroidDatasource().load(force: true);
      // The lists re-read the freshly written cache.
      ref.invalidate(fdroidAppsProvider);
      final meta = await FdroidDatasource.readMeta();
      if (mounted) setState(() => _fdMeta = meta);
      _toast(L10n.format(tr('cat_done'), [apps.length]));
    } catch (e) {
      _toast(e is AppException ? e.message : tr('cat_fail'));
    } finally {
      if (mounted) setState(() => _fdBusy = false);
    }
  }

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _clearCache() async {
    if (_cacheBytes == 0) {
      _toast(L10n.get('nothing_clear', ref.read(languageProvider)));
      return;
    }
    try {
      await ref.read(downloadRepositoryProvider).clearCache();
      if (!mounted) return;
      setState(() => _cacheBytes = 0);
      _toast(L10n.get('cleared', ref.read(languageProvider)));
    } catch (e) {
      _toast(friendly(e));
    }
  }

  Future<void> _reportDarkStore() async {
    final user = ref.read(currentUserProvider);
    if (user == null || user.isAnonymous) {
      _toast(L10n.get('chat_sign_in', ref.read(languageProvider)));
      return;
    }
    String device = '';
    try {
      final a = await DeviceInfoPlugin().androidInfo;
      device = '${a.manufacturer} ${a.model} (Android ${a.version.release})';
    } catch (_) {}
    if (!mounted) return;
    await showReportSheet(
      context,
      title: 'Report a problem',
      subtitle: 'DarkStore $_version',
      icon: Icons.bug_report_rounded,
      categories: const [
        ReportCategory('Bug', 'Bug', Icons.bug_report_rounded,
            'What went wrong? What did you tap?'),
        ReportCategory('Crash', 'Crash', Icons.error_rounded,
            'When does the app close or freeze?'),
        ReportCategory('Download', 'Download / install',
            Icons.download_rounded, 'Which app failed and what happened?'),
        ReportCategory('Account', 'Account', Icons.person_rounded,
            'Sign-in, profile or verification trouble…'),
        ReportCategory('Idea', 'Suggestion', Icons.lightbulb_rounded,
            'Tell us what to improve or add…'),
      ],
      onSubmit: (cat, text) =>
          ref.read(extraDatasourceProvider).submitDarkstoreReport(
                category: 'DarkStore: $cat',
                message: text,
                reporterUid: user.uid,
                reporterEmail: user.email ?? '',
                reporterName: user.displayName ?? '',
                appVersion: _version,
                device: device,
              ),
    );
  }

  // ───────────────────────── Orion-style building blocks ─────────────────────────

  static const _cats = <_Cat>[
    _Cat('account', Icons.person_rounded, 'Account & Premium',
        'Premium, invites, profile', Color(0xFF3D8BFF)),
    _Cat('look', Icons.palette_rounded, 'Look & feel',
        'Theme, language, motion', Color(0xFF8E6CFF)),
    _Cat('downloads', Icons.downloading_rounded, 'Downloads & storage',
        'Wi-Fi, installs, caches', Color(0xFF29B6F6)),
    _Cat('catalogue', Icons.sync_rounded, 'Open-source catalogue',
        'F-Droid & IzzyOnDroid', Color(0xFF1ABC9C)),
    _Cat('notifications', Icons.notifications_rounded, 'Notifications',
        'What DarkStore may tell you', Color(0xFFEC407A)),
    _Cat('system', Icons.memory_rounded, 'System', 'Battery and database',
        Color(0xFFFF9800)),
    _Cat('about', Icons.info_rounded, 'About', 'Version, legal, report',
        Color(0xFF2ECC71)),
  ];

  Widget _section(String title, List<Widget> rows) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 0, 10),
          child: Semantics(
            header: true,
            child: Text(title,
                style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: Pal.accentText)),
          ),
        ),
        ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: Column(children: [
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) const SizedBox(height: 2),
              rows[i],
            ],
          ]),
        ),
      ]),
    );
  }

  Widget _tonalIcon(IconData icon, Color c, {double size = 40}) {
    final (bg, fg) = orionTonal(c);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
      child: Icon(icon, size: size * .5, color: fg),
    );
  }

  Widget _row(IconData icon, String title,
      {String? desc, VoidCallback? onTap, Widget? trailing, Color? color}) {
    return Material(
      color: Pal.surface,
      borderRadius: BorderRadius.circular(4),
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(children: [
            _tonalIcon(icon, color ?? Pal.accent),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title,
                    style: TextStyle(
                        color: Pal.ink, fontSize: 16, fontWeight: FontWeight.w600)),
                if (desc != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(desc,
                        style: TextStyle(color: Pal.sub, fontSize: 13, height: 1.3)),
                  ),
              ]),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing],
          ]),
        ),
      ),
    );
  }

  /// Settings row with a source logo and a switch (the whole row flips it).
  Widget _sourceRow({
    required Widget logo,
    required String title,
    required String desc,
    required bool value,
    required Future<void> Function(bool) onChanged,
  }) {
    void flip() {
      PerfSettings.tick();
      onChanged(!value).catchError((Object e) => debugPrint('source switch failed: $e'));
    }

    return Material(
      color: Pal.surface,
      borderRadius: BorderRadius.circular(4),
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: flip,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(children: [
            logo,
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: TextStyle(color: Pal.ink, fontSize: 16, fontWeight: FontWeight.w600)),
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(desc, style: TextStyle(color: Pal.sub, fontSize: 13, height: 1.3)),
                ),
              ]),
            ),
            const SizedBox(width: 8),
            Switch(
              value: value,
              onChanged: (_) => flip(),
              thumbIcon: _switchIcon(value),
            ),
          ]),
        ),
      ),
    );
  }

  /// The icon on the switch's thumb. The thumb and track colours come from the app theme (white thumb on an accent
  /// track when ON). Do NOT pass `activeColor` to these switches: it overrides the theme's thumb colour, the thumb
  /// then gets the same colour as the track and only the tick floats on the track.
  WidgetStateProperty<Icon?> _switchIcon(bool on) => WidgetStateProperty.all(Icon(
        on ? Icons.check_rounded : Icons.close_rounded,
        size: 16,
        color: on ? Pal.accentFill : (Pal.dark ? const Color(0xFF2A3140) : Colors.white),
      ));

  Widget _chevron() => Icon(Icons.chevron_right_rounded, color: Pal.sub);

  /// Toggle row: the whole row and the switch both flip it.
  Widget _toggle(IconData icon, String title, String desc, bool value,
      Future<void> Function(bool) onChanged,
      {bool enabled = true}) {
    void flip() {
      if (!enabled) return;
      PerfSettings.tick();
      onChanged(!value).catchError((Object e) => debugPrint('pref write failed: $e'));
    }

    return _row(icon, title,
        desc: desc,
        onTap: enabled ? flip : null,
        trailing: Switch(
          value: value,
          onChanged: enabled ? (_) => flip() : null,
          thumbIcon: _switchIcon(value),
        ));
  }

  /// Orion's "Selectable": the selected card rounds up and tints.
  Widget _selectable(bool selected, String title, String? meta, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Tappable(
      radius: BorderRadius.circular(selected ? 28 : 16), selected: selected,
      onTap: () {
        PerfSettings.tick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: selected ? Pal.accent.withOpacity(.14) : Pal.surface,
          borderRadius: BorderRadius.circular(selected ? 28 : 16),
        ),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  style: TextStyle(
                      color: Pal.ink, fontSize: 16, fontWeight: FontWeight.w800)),
              if (meta != null)
                Text(meta, style: TextStyle(color: Pal.accentText, fontSize: 12.5)),
            ]),
          ),
          Icon(selected ? Icons.check_circle_rounded : Icons.chevron_right_rounded,
              color: selected ? Pal.accent : Pal.sub),
        ]),
      ),
    ));
  }

  Widget _caption(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(32, 4, 32, 8),
        child: Text(t, style: TextStyle(color: Pal.sub, fontSize: 12.5, height: 1.35)),
      );

  Widget _quickTile(IconData icon, String label, bool on, VoidCallback onTap) {
    return Expanded(
      child: SpringTap(
        radius: BorderRadius.circular(on ? 36 : 20),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutBack,
          height: 76,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: on ? Pal.accent : Pal.surface,
            borderRadius: BorderRadius.circular(on ? 36 : 20),
          ),
          child: Row(children: [
            Icon(icon, size: 24, color: on ? Colors.white : Pal.ink),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: on ? Colors.white : Pal.ink)),
                    Text(on ? 'On' : 'Off',
                        style: TextStyle(
                            fontSize: 12,
                            color: on ? Colors.white70 : Pal.sub)),
                  ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _bento(_Cat c, {bool compact = false, String? extra}) {
    final (bg, fg) = orionTonal(c.color);
    return SpringTap(
      radius: BorderRadius.circular(28),
      onTap: () => _open(c.id),
      child: Container(
        key: _cardKeys[c.id],
        clipBehavior: Clip.antiAlias,
        decoration:
            BoxDecoration(color: bg, borderRadius: BorderRadius.circular(28)),
        child: Stack(children: [
          Positioned(
            right: -34,
            bottom: -40,
            child: Container(
              width: 150,
              height: 150,
              decoration: ShapeDecoration(
                  color: fg.withOpacity(.09), shape: orionBlob(9, inner: .86)),
            ),
          ),
          Padding(
            padding: EdgeInsets.all(compact ? 14 : 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: compact ? 36 : 44,
                height: compact ? 36 : 44,
                decoration:
                    BoxDecoration(color: fg.withOpacity(.14), shape: BoxShape.circle),
                child: Icon(c.icon, color: fg, size: compact ? 18 : 22),
              ),
              const Spacer(),
              Text(c.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: fg,
                      fontSize: compact ? 15 : 18,
                      height: 1.1,
                      fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(extra ?? c.desc,
                  maxLines: compact ? 1 : 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: fg.withOpacity(.8), fontSize: 12)),
            ]),
          ),
        ]),
      ),
    );
  }

  // ───────────────────────── container transform ─────────────────────────

  void _open(String id) {
    PerfSettings.tick();
    final stackBox = _stackKey.currentContext?.findRenderObject() as RenderBox?;
    final cardBox =
        _cardKeys[id]?.currentContext?.findRenderObject() as RenderBox?;
    Rect? from;
    if (stackBox != null && cardBox != null && cardBox.attached) {
      final tl = stackBox.globalToLocal(cardBox.localToGlobal(Offset.zero));
      from = tl & cardBox.size;
    }
    setState(() {
      _openCat = id;
      _fromRect = from;
    });
    if (PerfSettings.noAnim.value) {
      _t.value = 1;
    } else {
      _t.forward(from: 0);
    }
  }

  Future<void> _close() async {
    if (_openCat == null) return;
    if (PerfSettings.noAnim.value) {
      _t.value = 0;
    } else {
      await _t.reverse();
    }
    if (mounted) setState(() => _openCat = null);
  }

  static const Map<String, String> _footer = {
    'account': 'Premium unlocks accent colours, filters and unlimited saved apps. Invite friends to earn it.',
    'look': 'Theme, language and motion apply instantly across DarkStore.',
    'downloads': 'Downloads keep running in the background, with progress in your notifications.',
    'catalogue': 'The open-source catalogue is stored on this phone, so browsing works offline.',
    'notifications': 'Switch off anything you do not want to hear about.',
    'system': 'Allowing background activity keeps downloads and update alerts reliable.',
    'about': 'DarkStore is built by the DarkRoot Team.',
  };

  Widget _overlay(Size size, dynamic user, dynamic lang, dynamic themeKey) {
    final c = _cats.firstWhere((e) => e.id == _openCat);
    final (bg, _) = orionTonal(c.color);
    final base = Pal.dark ? const Color(0xFF14161B) : const Color(0xFFF6F4FA);
    final pageBg = Color.alphaBlend(c.color.withOpacity(.10), base);
    final page = _catPage(c, user, lang, themeKey, size);
    return AnimatedBuilder(
      animation: _t,
      builder: (context, _) {
        final p = Curves.easeInOutCubicEmphasized.transform(_t.value);
        final from = _fromRect ??
            Rect.fromLTWH(size.width * .1, size.height * .4, size.width * .8, 120);
        final rect = Rect.lerp(from, Offset.zero & size, p)!;
        final contentOpacity = ((p - .5) / .5).clamp(0.0, 1.0).toDouble();
        return Positioned.fromRect(
          rect: rect,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28 * (1 - p)),
            child: ColoredBox(
              color: Color.lerp(bg, pageBg, p)!,
              child: Opacity(
                opacity: contentOpacity,
                child: OverflowBox(
                  alignment: Alignment.topLeft,
                  minWidth: size.width,
                  maxWidth: size.width,
                  minHeight: size.height,
                  maxHeight: size.height,
                  child: page,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _catPage(_Cat c, dynamic user, dynamic lang, dynamic themeKey, Size size) {
    final (bg, fg) = orionTonal(c.color);
    return Material(
      color: Colors.transparent,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 48),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 16, 0),
            child: Row(children: [
              IconButton(
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                onPressed: _close,
                icon: const Icon(Icons.arrow_back_ios_new, size: 20),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 84,
                height: 84,
                decoration: ShapeDecoration(color: bg, shape: orionBlob(9, inner: .86)),
                child: Icon(c.icon, size: 38, color: fg),
              ),
              const SizedBox(height: 16),
              Text(c.title,
                  style: TextStyle(
                      color: Pal.ink,
                      fontSize: 36,
                      height: 1.05,
                      fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(c.desc, style: TextStyle(color: Pal.sub, fontSize: 15)),
            ]),
          ),
          ..._pageBody(c.id, user, lang, themeKey),
          Padding(
            padding: const EdgeInsets.fromLTRB(40, 44, 40, 0),
            child: Column(children: [
              Container(
                width: 108,
                height: 108,
                decoration: ShapeDecoration(
                    color: bg.withOpacity(.8), shape: orionBlob(9, inner: .86)),
                child: Icon(c.icon, size: 46, color: fg),
              ),
              const SizedBox(height: 14),
              Text(_footer[c.id] ?? '',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Pal.sub, fontSize: 12.5, height: 1.4)),
            ]),
          ),
        ],
      ),
    );
  }

  // ───────────────────────── screen ─────────────────────────

  @override
  Widget build(BuildContext context) {
    final premium = ref.watch(isPremiumProvider);
    final user = ref.watch(currentUserProvider);
    final lang = ref.watch(languageProvider);
    final themeKey = ref.watch(themeKeyProvider);
    final open = _openCat != null;
    return PopScope(
      canPop: !open,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: StoreBackground(
          child: SafeArea(
            child: LayoutBuilder(builder: (context, box) {
              final size = Size(box.maxWidth, box.maxHeight);
              return Stack(key: _stackKey, children: [
                Column(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 4, 16, 0),
                    child: Row(children: [
                      IconButton(
                        tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                        onPressed: () => context.safeBack(),
                        icon: const Icon(Icons.arrow_back_ios_new, size: 20),
                      ),
                    ]),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.only(bottom: 40),
                      children: _hub(premium),
                    ),
                  ),
                ]),
                if (open) _overlay(size, user, lang, themeKey),
              ]);
            }),
          ),
        ),
      ),
    );
  }

  Widget _hubHeader(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 18, 16, 8),
        child: Text(t,
            style: TextStyle(
                fontSize: 13.5, fontWeight: FontWeight.w800, color: Pal.accentText)),
      );

  List<Widget> _hub(bool premium) {
    final cats = _cats;
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 16, 0),
        child: Text(ref.tr('set_title'),
            style: TextStyle(
                color: Pal.ink, fontSize: 40, height: 1.05, fontWeight: FontWeight.w800)),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 4, 16, 4),
        child: Text('DarkStore ${ref.tr('version')} $_version',
            style: TextStyle(color: Pal.sub, fontSize: 14)),
      ),
      _hubHeader('Quick toggles'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Row(children: [
          _quickTile(Icons.wifi_rounded, ref.tr('wifi_t'), _wifiOnly, () {
            setState(() => _wifiOnly = !_wifiOnly);
            AppPrefs.instance.setWifiOnly(_wifiOnly);
          }),
          const SizedBox(width: 8),
          _quickTile(Icons.install_mobile_rounded, ref.tr('auto_t'), _autoInstall, () {
            setState(() => _autoInstall = !_autoInstall);
            AppPrefs.instance.setAutoInstall(_autoInstall);
          }),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: ValueListenableBuilder2(
          a: PerfSettings.haptics,
          b: PerfSettings.highRefresh,
          builder: (context, haptics, smooth) => Row(children: [
            _quickTile(Icons.vibration_rounded, 'Haptics', haptics,
                () => PerfSettings.setHaptics(!haptics)),
            const SizedBox(width: 8),
            _quickTile(Icons.speed_rounded, 'Smooth motion', smooth,
                () => PerfSettings.setHighRefresh(!smooth)),
          ]),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: ValueListenableBuilder2(
          a: PerfSettings.noAnim,
          b: PerfSettings.mode,
          builder: (context, noAnim, mode) => Row(children: [
            _quickTile(Icons.motion_photos_off_rounded, 'No animations', noAnim,
                () => PerfSettings.setNoAnim(!noAnim)),
            const SizedBox(width: 8),
            _quickTile(Icons.bolt_rounded, 'Boost mode', mode == PerfMode.boost,
                () => PerfSettings.setMode(
                    mode == PerfMode.boost ? PerfMode.auto : PerfMode.boost)),
          ]),
        ),
      ),
      _hubHeader('Everything else'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(children: [
          SizedBox(
            height: 156,
            child: _bento(cats[0],
                extra: premium ? 'Premium active · invites · profile' : null),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 268,
            child: Row(children: [
              Expanded(child: _bento(cats[1])),
              const SizedBox(width: 8),
              Expanded(
                child: Column(children: [
                  Expanded(child: _bento(cats[2], compact: true)),
                  const SizedBox(height: 8),
                  Expanded(child: _bento(cats[3], compact: true)),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 8),
          SizedBox(height: 140, child: _bento(cats[4])),
          const SizedBox(height: 8),
          SizedBox(
            height: 132,
            child: Row(children: [
              Expanded(child: _bento(cats[5], compact: true)),
              const SizedBox(width: 8),
              Expanded(child: _bento(cats[6], compact: true)),
            ]),
          ),
        ]),
      ),
    ];
  }

  List<Widget> _pageBody(String id, dynamic authUser, dynamic lang, dynamic themeKey) {
    final isMember = authUser != null && !authUser.isAnonymous;
    switch (id) {
      case 'account':
        return [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: PremiumCard(),
          ),
          _section(ref.tr('set_account'), [
            _row(Icons.card_giftcard_rounded, 'Invite friends',
                desc: 'Earn Premium with referrals',
                onTap: () => context.push('/referral'),
                trailing: _chevron()),
            if (isMember)
              _row(Icons.upload_file_rounded, 'Add new app',
                  desc: 'Send an app for review',
                  onTap: () => context.push('/submit'),
                  trailing: _chevron()),
            if (isMember && !authUser.emailVerified && authUser.email != null)
              _row(Icons.mark_email_unread_rounded, 'Verify e-mail',
                  desc: authUser.email ?? '',
                  onTap: () => showEmailVerificationPopup(context),
                  trailing: _chevron()),
            if (isMember)
              _row(Icons.person_rounded, 'Edit profile',
                  onTap: () => context.push('/profile'), trailing: _chevron()),
          ]),
        ];
      case 'look':
        return [
          _section(ref.tr('g_appearance'), [
            for (final t in const [
              ['system', 'System'],
              ['light', 'light'],
              ['dark', 'dark'],
              ['amoled', 'oled_t'],
            ])
              _selectable(
                themeKey == t[0],
                t[0] == 'system' ? 'System' : ref.tr(t[1]),
                t[0] == 'amoled' ? ref.tr('oled_s') : null,
                () => ref.read(themeKeyProvider.notifier).setTheme(t[0]),
              ),
          ]),
          _section(ref.tr('g_language'), [
            for (final l in kLanguages)
              _selectable(
                lang == l.code,
                l.nativeName,
                l.nativeName == l.englishName ? null : l.englishName,
                () => ref.read(languageProvider.notifier).setLanguage(l.code),
              ),
          ]),
          _caption(ref.tr('lang_note')),
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 16, 32, 2),
            child: Text('Performance',
                style: TextStyle(
                    fontSize: 13.5, fontWeight: FontWeight.w800, color: Pal.accentText)),
          ),
          ValueListenableBuilder<PerfMode>(
            valueListenable: PerfSettings.mode,
            builder: (context, m, _) => Column(children: [
              _caption(m == PerfMode.auto
                  ? 'Auto picks ${PerfSettings.effective.name[0].toUpperCase()}${PerfSettings.effective.name.substring(1)} for this phone. Lite uses the least image memory; Boost keeps more images ready so scrolling back never reloads them.'
                  : 'Lite uses the least image memory and stops decorative motion; Boost keeps more images ready so scrolling back never reloads them.'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<PerfMode>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: PerfMode.auto, label: Text('Auto')),
                      ButtonSegment(value: PerfMode.lite, label: Text('Lite')),
                      ButtonSegment(value: PerfMode.balanced, label: Text('Balanced')),
                      ButtonSegment(value: PerfMode.boost, label: Text('Boost')),
                    ],
                    selected: {m},
                    onSelectionChanged: (s) {
                      PerfSettings.tick();
                      PerfSettings.setMode(s.first);
                    },
                  ),
                ),
              ),
            ]),
          ),
          ValueListenableBuilder2(
            a: PerfSettings.haptics,
            b: PerfSettings.noAnim,
            builder: (context, haptics, noAnim) => _section('Motion & feel', [
              _toggle(Icons.touch_app_rounded, 'Haptic feedback',
                  'Tactile taps on buttons and toggles', haptics,
                  (v) => PerfSettings.setHaptics(v)),
              _toggle(Icons.motion_photos_off_rounded, 'Disable animations',
                  'Every transition and image fade snaps instantly', noAnim,
                  (v) => PerfSettings.setNoAnim(v)),
            ]),
          ),
          ValueListenableBuilder<bool>(
            valueListenable: PerfSettings.fullScreen,
            builder: (context, full, _) => _section('Screen', [
              _toggle(Icons.fullscreen_rounded, 'Hide system bars',
                  'Full screen: hides the status bar and the navigation bar. Swipe from the edge to show them for a moment.',
                  full, (v) => PerfSettings.setFullScreen(v)),
            ]),
          ),
        ];
      case 'downloads':
        return [
          _section(ref.tr('g_downloads'), [
            _toggle(Icons.wifi_rounded, ref.tr('wifi_t'), ref.tr('wifi_s'),
                _wifiOnly, (v) {
              setState(() => _wifiOnly = v);
              return AppPrefs.instance.setWifiOnly(v);
            }, enabled: _loaded),
            _toggle(Icons.install_mobile_rounded, ref.tr('auto_t'),
                ref.tr('auto_s'), _autoInstall, (v) {
              setState(() => _autoInstall = v);
              return AppPrefs.instance.setAutoInstall(v);
            }, enabled: _loaded),
            _row(Icons.cleaning_services_rounded, ref.tr('cache_t'),
                desc: ref.tr('cache_s', [_fmtBytes(_cacheBytes)]),
                trailing: TextButton(
                  onPressed: _loaded ? _clearCache : null,
                  child: Text(ref.tr('clear')),
                )),
          ]),
          _section('Images', [
            _row(Icons.image_rounded, 'Image cache',
                desc: 'Saved on this phone: ${_fmtBytes(_imgBytes)} · $_imgFiles pictures\n'
                    'Kept ready in memory: ${_fmtBytes(PaintingBinding.instance.imageCache.currentSizeBytes)}',
                trailing: TextButton(
                  onPressed: () async {
                    await ImageHub.clearAll();
                    PaintingBinding.instance.imageCache.clear();
                    PaintingBinding.instance.imageCache.clearLiveImages();
                    _imgCleared++;
                    await _loadImgUsage();
                  },
                  child: Text(ref.tr('clear')),
                )),
          ]),
        ];
      case 'catalogue':
        final orionOn = ref.watch(orionEnabledProvider);
        final fdOn = ref.watch(fdroidEnabledProvider);
        final cs = ref.watch(catalogStatusProvider);
        String syncLine(bool busy, bool err, int n) => busy
            ? (n > 0 ? '$n apps · refreshing quietly in the background' : 'Preparing in the background…')
            : err
                ? 'Could not refresh now, will try again later'
                : '$n apps ready';
        return [
          _section('Open source apps', [
            _sourceRow(
              logo: const SourceLogo(assetName: 'orion', icon: Icons.public_rounded, color: Color(0xFF7C4DFF)),
              title: 'Open source catalogue (Orion)',
              desc: orionOn
                  ? 'On · ${syncLine(cs.orionBusy, cs.orionError, cs.orionCount)}'
                  : 'Off: Orion apps are hidden and nothing is loaded.',
              value: orionOn,
              onChanged: (v) async {
                await setSourceEnabled(ref, orion: v);
                _toast(v ? 'Orion catalogue is on' : 'Orion catalogue is off');
              },
            ),
            _sourceRow(
              logo: const SourceLogo(assetName: 'fdroid', icon: Icons.android_rounded, color: Color(0xFF2E9E5B)),
              title: 'F-Droid & IzzyOnDroid',
              desc: fdOn
                  ? 'On · ${syncLine(cs.fdBusy, cs.fdError, cs.fdCount)}'
                  : 'Off (default): nothing from F-Droid is downloaded or loaded, so the app stays fast.',
              value: fdOn,
              onChanged: (v) async {
                await setSourceEnabled(ref, fdroid: v);
                _toast(v ? 'F-Droid is on. Loading in the background…' : 'F-Droid is off');
              },
            ),
          ]),
          if (fdOn)
          _section(tr('g_opensrc'), [
            _row(
              Icons.sync_rounded,
              tr('cat_t'),
              desc: _fdBusy
                  ? tr('cat_busy')
                  : _fdMeta == null
                      ? 'F-Droid & IzzyOnDroid · not refreshed yet'
                      : 'F-Droid & IzzyOnDroid · ${_fdMeta!.count} apps · updated ${_ago(_fdMeta!.updated)}',
              trailing: _fdBusy
                  ? SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                          strokeWidth: 2.4, color: Pal.accent))
                  : TextButton(onPressed: _refreshCatalogue, child: Text(tr('cat_btn'))),
            ),
          ]),
        ];
      case 'notifications':
        return [
          _section(ref.tr('g_notifications'), [
            _row(Icons.notifications_active_rounded, ref.tr('n_test'),
                desc: ref.tr('n_test_s'),
                trailing: TextButton(
                  onPressed: _sendTestNotification,
                  child: Text(ref.tr('n_test_btn')),
                )),
            if (!_notifAllowed)
              _row(Icons.notifications_off_rounded, ref.tr('blocked_t'),
                  desc: ref.tr('blocked_s'),
                  color: Colors.redAccent,
                  trailing: TextButton(
                    onPressed: () async {
                      await openAppSettings();
                    },
                    child: Text(ref.tr('open')),
                  )),
            _toggle(Icons.new_releases_rounded, ref.tr('n_new'), ref.tr('n_new_s'),
                _notifyNew, (v) {
              setState(() => _notifyNew = v);
              return AppPrefs.instance.setNotifyNewApps(v);
            }, enabled: _loaded),
            _toggle(Icons.system_update_rounded, ref.tr('n_upd'), ref.tr('n_upd_s'),
                _notifyUpd, (v) {
              setState(() => _notifyUpd = v);
              return AppPrefs.instance.setNotifyUpdates(v);
            }, enabled: _loaded),
            _toggle(Icons.campaign_rounded, ref.tr('n_ann'), ref.tr('n_ann_s'),
                _notifyAnn, (v) {
              setState(() => _notifyAnn = v);
              return AppPrefs.instance.setNotifyAnnouncements(v);
            }, enabled: _loaded),
            _toggle(Icons.fact_check_rounded, ref.tr('n_sub'), ref.tr('n_sub_s'),
                _notifySub, (v) {
              setState(() => _notifySub = v);
              return AppPrefs.instance.setNotifySubmissions(v);
            }, enabled: _loaded),
            _toggle(Icons.chat_rounded, ref.tr('n_chat'), ref.tr('n_chat_s'),
                _notifyChat, (v) {
              setState(() => _notifyChat = v);
              return AppPrefs.instance.setNotifyChat(v);
            }, enabled: _loaded),
          ]),
        ];
      case 'system':
        return [
          _section(ref.tr('g_system'), [
            _row(Icons.battery_saver_rounded, ref.tr('sys_bg'),
                desc: ref.tr('sys_bg_s'),
                trailing: _batteryFree
                    ? Text(ref.tr('enabled'),
                        style: const TextStyle(
                            color: Colors.green, fontWeight: FontWeight.w700))
                    : TextButton(
                        onPressed: () async {
                          try {
                            await Permission.ignoreBatteryOptimizations.request();
                            final ok =
                                await Permission.ignoreBatteryOptimizations.isGranted;
                            if (mounted) setState(() => _batteryFree = ok);
                          } catch (e) {
                            _toast(friendly(e));
                          }
                        },
                        child: Text(ref.tr('activate')),
                      )),
            _row(Icons.storage_rounded, ref.tr('sys_db'),
                desc: ref.tr('sys_db_s'),
                trailing: Text(ref.tr('active'),
                    style: const TextStyle(
                        color: Colors.green, fontWeight: FontWeight.w700))),
          ]),
        ];
      default: // about
        return [
          _section(ref.tr('g_about'), [
            _row(Icons.rocket_launch_rounded, 'Publish your own app',
                desc: 'How to submit and publish an app on DarkStore',
                trailing: _chevron(),
                onTap: () => context.push('/publish-guide')),
            _row(Icons.info_rounded, 'DarkRoot Store',
                desc: '${ref.tr('version')} $_version'),
            _row(Icons.policy_rounded, ref.tr('legal_t'),
                desc: ref.tr('legal_s'),
                onTap: () => showAppPolicyDialog(context, ref),
                trailing: _chevron()),
            _row(Icons.support_agent_rounded, ref.tr('help_title'),
                desc: ref.tr('help_s'),
                onTap: () => context.push('/help'),
                trailing: _chevron()),
            _row(Icons.flag_rounded, 'Report a problem',
                onTap: _reportDarkStore, trailing: _chevron()),
          ]),
          _caption(ref.tr('about_desc')),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
            child: Text(ref.tr('catalogue_credit'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, height: 1.4, color: Pal.mute)),
          ),
        ];
    }
  }
}

class _Cat {
  final String id;
  final IconData icon;
  final String title;
  final String desc;
  final Color color;
  const _Cat(this.id, this.icon, this.title, this.desc, this.color);
}

/// Rebuilds when either of two notifiers changes.
class ValueListenableBuilder2<A, B> extends StatelessWidget {
  final ValueListenable<A> a;
  final ValueListenable<B> b;
  final Widget Function(BuildContext, A, B) builder;
  const ValueListenableBuilder2(
      {super.key, required this.a, required this.b, required this.builder});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<A>(
        valueListenable: a,
        builder: (context, av, _) => ValueListenableBuilder<B>(
          valueListenable: b,
          builder: (context, bv, __) => builder(context, av, bv),
        ),
      );
}
