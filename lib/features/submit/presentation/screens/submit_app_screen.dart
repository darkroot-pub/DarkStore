import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../../core/utils/app_size.dart';
import '../../../../core/utils/link_resolver.dart';
import '../../../../core/utils/game_categories.dart';
import '../../../../core/utils/safe_back.dart';
import '../../../../widgets/app_dialog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/services/image_upload_service.dart';
import '../../../../core/services/terms_service.dart';
import '../../../../core/services/security_api.dart';
import '../../../../core/utils/providers.dart';
import '../../../../features/orion/presentation/widgets/orion_motion.dart' show Reveal;
import '../../../../widgets/apk_link_check.dart';
import '../../../../widgets/apk_reader_card.dart';
import '../../../../widgets/security_status.dart';
import '../../../../data/models/app_model.dart';
import '../../../../data/models/submission_model.dart';
import '../../../../widgets/store_scaffold.dart';
import '../../../../widgets/adaptive_shot.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../theme/palette.dart';
import '../../../../widgets/ui_kit.dart';
import '../../../../core/errors/app_error.dart';
import '../../../../widgets/feature_off_view.dart';
import '../../../../core/state/announce_provider.dart';

final _kCategories = [
  'Tools',
  'Games',
  ...kGameGenres,
  'Social',
  'Productivity',
  'Education',
  'Entertainment',
  'Music & Audio',
  'Photography',
  'Communication',
  'Finance',
  'Lifestyle',
  'Other',
];

const int _kMaxPending = 3;
const int _kMaxPer24h = 5;
const int _kMaxScreenshots = 6;
final _kPackageRe = RegExp(r'^[a-zA-Z][a-zA-Z0-9_]*(\.[a-zA-Z][a-zA-Z0-9_]*)+$');

/// Add a new app, or (with [updateAppId]) publish a new version / new
/// screenshots for one of your apps. Everything goes through review.
class SubmitAppScreen extends ConsumerStatefulWidget {
  final String? updateAppId;

  /// Edit the store page of [updateAppId] (name, description, screenshots, icon, video, APK link…).
  /// No version change is needed; a new APK link is scanned first, the rest goes live at once.
  final bool editOnly;
  const SubmitAppScreen({super.key, this.updateAppId, this.editOnly = false});
  @override
  ConsumerState<SubmitAppScreen> createState() => _SubmitAppScreenState();
}

class _SubmitAppScreenState extends ConsumerState<SubmitAppScreen> {
  final _name = TextEditingController();
  final _package = TextEditingController();
  final _version = TextEditingController(text: '1.0');
  final _versionCode = TextEditingController(text: '1');
  final _desc = TextEditingController();
  final _changelog = TextEditingController();
  final _apk = TextEditingController();
  final _size = TextEditingController();
  final _video = TextEditingController();
  final _release = TextEditingController();
  bool _upcoming = false;
  String _logo = '';
  final List<String> _shots = [];
  String _category = _kCategories.first;
  bool _hasAds = false;
  bool _busy = false;
  bool _uploading = false;
  bool _detecting = false;
  bool _prefilled = false;
  String? _msg;
  AppModel? _original;

  bool get _isUpdate => widget.updateAppId != null;
  bool get _edit => widget.editOnly && _isUpdate;
  final _scroll = ScrollController();

  // ── APK link first: the backend reads the file and the form fills itself ──
  ApkInspection? _insp;
  bool _reading = false;
  String? _inspError;
  bool _inspOffline = false; // the scanner could not be reached (not the developer's fault)
  DateTime? _scannerDownAt; // when it last failed: auto-read pauses briefly, "Try again" never does
  String _inspUrl = ''; // the link the current result belongs to
  Timer? _inspTimer;
  final List<String> _filled = [];
  List<String> _inspWarnings = const [];

  @override
  void initState() {
    super.initState();
    _apk.addListener(_onApkText);
  }

  void _onApkText() {
    if (_edit || kSecurityApi.isEmpty) return;
    final raw = _apk.text.trim();
    _inspTimer?.cancel();
    if (raw.isEmpty || raw == _inspUrl || ApkLink.validate(raw) != null) return;
    if (_original != null && raw == _original!.apkUrl) return; // the old build's link: nothing to read
    final down = _scannerDownAt;
    if (down != null && DateTime.now().difference(down) < const Duration(seconds: 45)) return;
    _inspTimer = Timer(const Duration(milliseconds: 900), () => unawaited(_readApk()));
  }

  /// Reads the APK behind the link and fills the EMPTY (or still default) fields. Never overwrites
  /// something the developer typed. A failure only means the form is filled by hand, as before.
  Future<void> _readApk({bool overwrite = false}) async {
    final raw = _apk.text.trim();
    if (_reading || kSecurityApi.isEmpty || raw.isEmpty) return;
    final bad = ApkLink.validate(raw);
    if (bad != null) {
      setState(() {
        _inspError = bad;
        _inspOffline = false;
        _insp = null;
      });
      return;
    }
    final url = ApkLink.normalize(raw);
    setState(() {
      _reading = true;
      _inspError = null;
      _inspOffline = false;
    });
    try {
      final r = await SecurityApi.inspectApk(url);
      if (!mounted) return;
      _inspUrl = raw;
      _scannerDownAt = null;
      _applyInspection(r, overwrite: overwrite);
    } on SecurityApiException catch (e) {
      if (!mounted) return;
      // No answer (offline, timeout) or a server fault: the scanner is down, not the link.
      final down = e.status == 0 || e.status >= 500;
      if (down) _scannerDownAt = DateTime.now();
      setState(() {
        _insp = null;
        _inspOffline = down;
        _inspError = down
            ? 'Auto-fill is paused: the DarkStore scanner is not reachable right now.'
            : (e.status == 404 || e.status == 405
                ? 'Automatic reading is not available yet. Fill the fields by hand.'
                : e.message);
      });
    } catch (_) {
      if (!mounted) return;
      _scannerDownAt = DateTime.now();
      setState(() {
        _insp = null;
        _inspOffline = true;
        _inspError = 'Auto-fill is paused: the DarkStore scanner is not reachable right now.';
      });
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  void _applyInspection(ApkInspection r, {bool overwrite = false}) {
    final filled = <String>[];
    bool empty(TextEditingController c, [String? dflt]) {
      final t = c.text.trim();
      return t.isEmpty || (dflt != null && t == dflt);
    }

    void put(TextEditingController c, String v, String label, {String? dflt, bool lock = false}) {
      if (v.isEmpty || lock) return;
      if (overwrite || empty(c, dflt)) {
        if (c.text != v) {
          c.text = v;
          filled.add(label);
        }
      }
    }

    put(_name, r.appLabel, 'name');
    put(_package, r.packageName, 'package', lock: _isUpdate);
    put(_version, r.versionName, 'version name', dflt: '1.0');
    if (r.versionCode > 0) put(_versionCode, '${r.versionCode}', 'version code', dflt: '1');
    put(_size, r.sizeLabel, 'size');

    final w = <String>[];
    final orig = _original;
    if (_isUpdate && orig != null) {
      if (r.packageName.isNotEmpty && r.packageName != orig.packageName) {
        w.add('This APK is "${r.packageName}" but the app you are updating is "${orig.packageName}". It will be rejected.');
      }
      if (r.versionCode > 0 && r.versionCode <= orig.versionCode) {
        w.add('Version code ${r.versionCode} is not higher than the published ${orig.versionCode}. An update needs a higher number.');
      }
    }
    if (r.debuggable) w.add('This is a debug build. Publish a release build.');
    if (r.signatureVerified == false) w.add('The signature could not be verified. Sign the APK again.');
    if ((r.targetSdk ?? 99) < 30) w.add('It targets an old Android version (API ${r.targetSdk}). New phones may warn about it.');
    if (r.versionName.isEmpty) w.add('The APK has no version name; enter one yourself.');

    setState(() {
      _insp = r;
      _filled
        ..clear()
        ..addAll(filled);
      _inspWarnings = w;
      _inspError = null;
    });
  }

  /// My pending submission for the package being edited (null when none).
  SubmissionModel? _pendingHere(List<SubmissionModel>? list) {
    final pkg = (_original?.packageName ?? _package.text).trim().toLowerCase();
    if (pkg.isEmpty || list == null) return null;
    for (final s in list) {
      if (s.isPending && s.packageName.toLowerCase() == pkg) return s;
    }
    return null;
  }

  @override
  void dispose() {
    _inspTimer?.cancel();
    _apk.removeListener(_onApkText);
    _name.dispose();
    _package.dispose();
    _version.dispose();
    _versionCode.dispose();
    _desc.dispose();
    _changelog.dispose();
    _apk.dispose();
    _size.dispose();
    _video.dispose();
    _release.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _prefill(AppModel a) {
    _prefilled = true;
    _original = a;
    _name.text = a.name;
    _package.text = a.packageName;
    _version.text = a.version;
    _versionCode.text = '${a.versionCode}';
    _desc.text = a.description;
    _apk.text = a.apkUrl;
    // keep the published size; the developer re-checks it for a new build
    _size.text = a.sizeLabel;
    _video.text = a.videoUrl;
    _logo = a.logo;
    _shots
      ..clear()
      ..addAll(a.screenshots);
    _hasAds = a.hasAds;
    _upcoming = a.isUpcoming;
    _release.text = a.expectedRelease;
    _category = _kCategories.contains(a.category) ? a.category : 'Other';
  }

  void _say(String m) {
    if (!mounted) return;
    setState(() => _msg = m);
  }

  /// Empties the form after a new app was submitted, so nothing of it is left to be sent twice.
  void _resetForm() {
    for (final c in [_name, _package, _desc, _changelog, _apk, _size, _video, _release]) {
      c.clear();
    }
    _version.text = '1.0';
    _versionCode.text = '1';
    setState(() {
      _upcoming = false;
      _logo = '';
      _shots.clear();
      _category = _kCategories.first;
      _hasAds = false;
    });
    if (_scroll.hasClients) {
      _scroll.animateTo(0, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
    }
  }

  Future<void> _pickLogo() async {
    await _upload((url) => _logo = url);
  }

  /// Pick several screenshots at once (portrait or landscape) and upload them one by one.
  Future<void> _addShot() async {
    final left = _kMaxScreenshots - _shots.length;
    if (left <= 0) {
      _say('Up to $_kMaxScreenshots screenshots.');
      return;
    }
    if (_uploading) return;
    setState(() {
      _uploading = true;
      _msg = null;
    });
    try {
      final files = await ImageUploadService.instance.pickMany(limit: left);
      var done = 0;
      for (final f in files) {
        if (_shots.length >= _kMaxScreenshots || !mounted) break;
        setState(() => _msg = 'Uploading screenshot ${done + 1} of ${files.length}…');
        try {
          final url = await ImageUploadService.instance.upload(f, folder: 'submissions');
          if (!mounted) return;
          setState(() => _shots.add(url));
          done++;
        } on ImageUploadException catch (e) {
          _say('${f.name}: ${e.message}');
          return;
        }
      }
      if (mounted && files.isNotEmpty) {
        setState(() => _msg = files.length > left ? 'Added $done (limit is $_kMaxScreenshots).' : null);
      }
    } catch (e) {
      _say('$e');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _upload(void Function(String url) onUrl) async {
    if (_uploading) return;
    setState(() {
      _uploading = true;
      _msg = null;
    });
    try {
      final url =
          await ImageUploadService.instance.pickAndUpload(folder: 'submissions');
      if (!mounted) return;
      if (url != null) setState(() => onUrl(url));
    } on ImageUploadException catch (e) {
      _say(e.message);
    } catch (e) {
      _say('$e');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  /// Reads the real file size from the APK link (HEAD, then a 1-byte range
  /// request that is cancelled as soon as the headers arrive, so the APK is
  /// never downloaded) and fills the field with it.
  Future<void> _detectSize() async {
    final url = _apk.text.trim();
    if (!url.startsWith('http')) {
      _say('Enter the APK link first.');
      return;
    }
    if (_detecting) return;
    setState(() {
      _detecting = true;
      _msg = null;
    });
    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 12),
      receiveTimeout: const Duration(seconds: 12),
      followRedirects: true,
      validateStatus: (c) => c != null && c < 500,
    ));
    final cancel = CancelToken();
    try {
      final direct = await LinkResolver.resolve(dio, url);
      int? bytes;
      try {
        final h = await dio.head(direct);
        if (h.statusCode == 200 || h.statusCode == 206) {
          bytes = int.tryParse(h.headers.value('content-length') ?? '');
        }
      } catch (_) {}
      if (bytes == null || bytes <= 0) {
        final r = await dio.get<ResponseBody>(
          direct,
          cancelToken: cancel,
          options: Options(
              responseType: ResponseType.stream,
              headers: {'Range': 'bytes=0-0'}),
        );
        if (r.statusCode == 200 || r.statusCode == 206) {
          final total = int.tryParse(
              (r.headers.value('content-range') ?? '').split('/').last);
          bytes = total ?? int.tryParse(r.headers.value('content-length') ?? '');
        }
        cancel.cancel(); // never pull the body
      }
      if (!mounted) return;
      if (bytes == null || bytes < 20 * 1024) {
        _say('Could not read the size from this link. Enter it yourself.');
      } else {
        final label = AppSize.fromBytes(bytes);
        setState(() {
          _size.text = label;
          _msg = 'Found $label from the link. Check it matches your APK.';
        });
      }
    } on LinkException catch (e) {
      _say('${e.message} Enter the size yourself.');
    } catch (_) {
      if (!cancel.isCancelled) {
        _say('Could not read the size from this link. Enter it yourself.');
      }
    } finally {
      dio.close(force: true);
      if (mounted) setState(() => _detecting = false);
    }
  }

  Future<bool> _ensureTerms(String email, String name) async {
    final terms = TermsService();
    if (await terms.isAccepted()) return true;
    if (!mounted) return false;
    final ok = await showConfirmDialog(
      context,
      icon: Icons.gavel_rounded,
      title: 'Developer terms',
      message: 'By submitting you confirm you own the rights to this app, it '
          'contains no malware, and you accept the DarkStore developer '
          'terms and content policy.',
      confirmText: 'I agree',
    );
    if (!ok) return false;
    await terms.accept();
    try {
      await ref.read(extraDatasourceProvider).saveTermsAgreement(
            id: email.replaceAll(RegExp(r'[^A-Za-z0-9]'), '_'),
            email: email,
            name: name,
          );
    } catch (_) {
      // local acceptance is enough; the server record is best-effort
    }
    return true;
  }

  Future<void> _submit() async {
    final user = ref.read(currentUserProvider);
    final email = user?.email ?? '';
    if (user == null || user.isAnonymous || email.isEmpty) {
      _say('Sign in with your e-mail account to submit.');
      return;
    }
    final name = _name.text.trim();
    final pkg = _package.text.trim();
    final apk = ApkLink.normalize(_apk.text.trim()); // the direct link the backend will fetch
    final vName = _version.text.trim();
    final vCode = int.tryParse(_versionCode.text.trim()) ?? 0;
    if (name.isEmpty || pkg.isEmpty || vName.isEmpty) {
      _say('Name, package and version are required.');
      return;
    }
    if (!_upcoming && apk.isEmpty) {
      _say('APK link is required. Turn on "Upcoming app" if it is not '
          'released yet.');
      return;
    }
    if (_upcoming && _release.text.trim().isEmpty) {
      _say('Tell users when it is coming (for example "December 2026").');
      return;
    }
    if (!_kPackageRe.hasMatch(pkg)) {
      _say('Package name must look like com.example.app');
      return;
    }
    if (apk.isNotEmpty) {
      final bad = ApkLink.validate(_apk.text.trim());
      if (bad != null) {
        _say(bad);
        return;
      }
    }
    if (vCode < 1) {
      _say('Version code must be a positive number.');
      return;
    }
    // App size: required for a released app (users see it before they
    // download), optional only while it is "upcoming" and has no APK yet.
    final sizeText = _size.text.trim();
    AppSize? size;
    if (sizeText.isNotEmpty || !_upcoming) {
      size = AppSize.parse(sizeText);
      if (size == null) {
        _say(AppSize.problem(sizeText) ?? 'Enter the app size.');
        return;
      }
    }
    if (_desc.text.trim().length < 20) {
      _say('Please write a description (at least 20 characters).');
      return;
    }
    if (_logo.isEmpty) {
      _say('Please add an app icon.');
      return;
    }
    final minShots = _upcoming ? 1 : 2;
    if (_shots.length < minShots) {
      _say('Add at least $minShots screenshot${minShots == 1 ? '' : 's'}.');
      return;
    }

    setState(() {
      _busy = true;
      _msg = null;
    });
    final ds = ref.read(extraDatasourceProvider);
    var lockHeld = false;
    try {
      if (!await _ensureTerms(email, user.displayName ?? email)) {
        return;
      }

      final all = await ds.fetchSubmissionsFor(email, pkg);
      final mine = email.toLowerCase();
      final pkgLower = pkg.toLowerCase();

      if (all.any((s) =>
          s.isPending && s.packageName.toLowerCase() == pkgLower)) {
        _say('A submission for this package is already waiting for review.');
        return;
      }
      final myPending = all
          .where((s) => s.isPending && s.submittedBy.toLowerCase() == mine)
          .length;
      if (myPending >= _kMaxPending) {
        _say('You already have $_kMaxPending submissions pending. '
            'Wait for review or withdraw one.');
        return;
      }
      final dayAgo =
          DateTime.now().millisecondsSinceEpoch - const Duration(hours: 24).inMilliseconds;
      final recent = all
          .where((s) =>
              s.submittedBy.toLowerCase() == mine && s.createdAt >= dayAgo)
          .length;
      if (recent >= _kMaxPer24h) {
        _say('Daily limit reached ($_kMaxPer24h submissions per 24 hours).');
        return;
      }

      // Ownership + version rules against the published catalogue.
      final apps = await ref.read(allAppsProvider.future);
      final published = apps
          .where((a) => a.packageName.toLowerCase() == pkgLower)
          .toList();
      if (published.isNotEmpty) {
        final owner = published.first.submittedBy.toLowerCase();
        if (owner.isNotEmpty && owner != mine) {
          _say('This package already belongs to another developer.');
          return;
        }
        if (!_isUpdate) {
          _say('You already published this package. Use "Edit" or "Update" on it.');
          return;
        }
        // No version bump is required: the same version (or a fixed build of it) can be sent again.
        // The APK's own version is what the store shows after the security check.
      } else if (_isUpdate) {
        _say('The original app could not be found.');
        return;
      }

      final lockOwner = await ds.fetchSubmissionLockOwner(pkg);
      if (lockOwner == null) {
        _say('Could not verify the package lock. Check your connection.');
        return;
      }
      if (lockOwner.isNotEmpty && lockOwner.toLowerCase() != mine) {
        _say('This package is locked by another developer.');
        return;
      }
      if (!await ds.acquireSubmissionLock(pkg, email)) {
        _say('Could not reserve this package. Try again.');
        return;
      }
      lockHeld = true;

      final ts = DateTime.now().millisecondsSinceEpoch;
      // The developer name is ALWAYS users/{uid}/devName (what the owner set
      // in Edit profile) — never the Google/Auth display name, which does not
      // change when the profile is edited.
      var devName = '';
      try {
        final prof = await ref
            .read(userProfileProvider(user.uid).future)
            .timeout(const Duration(seconds: 6));
        devName = prof?.bestName.trim() ?? '';
      } catch (_) {}
      if (devName.isEmpty) devName = (user.displayName ?? '').trim();
      if (devName.isEmpty) devName = email.split('@').first;

      await ds.saveSubmission('sub_$ts', {
        'id': 'sub_$ts',
        'name': name,
        'packageName': pkg,
        'version': vName,
        'versionCode': vCode,
        'description': _desc.text.trim(),
        'developer': devName,
        'logo': _logo,
        'apkUrl': apk,
        'screenshots': _shots.join(','),
        'category': _category,
        'size': size?.label ?? '',
        'status': 'Pending',
        'feedback': '',
        'submittedBy': email,
        'changelog': _changelog.text.trim(),
        'videoUrl': _video.text.trim(),
        'hasAds': _hasAds,
        'isUpdateSubmission': _isUpdate,
        'isUpcoming': _upcoming,
        'expectedRelease': _upcoming ? _release.text.trim() : '',
        // createdAt: set by the database (server time).
      });
      lockHeld = false; // stays reserved until review / withdrawal
      // Start the automatic security check (signature, VirusTotal, permissions).
      // It never blocks the submission: if the service is unreachable the card
      // in "Your submissions" starts it again by itself.
      var checking = false;
      if (SecurityApi.enabled && !_upcoming) {
        try {
          await SecurityApi.process('sub_$ts');
          checking = true;
        } catch (_) {}
      }
      if (!mounted) return;
      final wasUpcoming = _upcoming;
      if (!_isUpdate) _resetForm();
      setState(() => _msg = wasUpcoming
          ? 'Submitted as an upcoming app — waiting for review.'
          : (checking
              ? 'Submitted — the security check has started. Follow it below.'
              : 'Submitted. The scanner is busy or offline, so the security check will start by itself as soon as it is back.'));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(checking
                ? 'Submitted — security check started'
                : 'Submitted — the security check will run later')),
      );
      if (_isUpdate) context.pop();
    } catch (e) {
      if (lockHeld) await ds.releaseSubmissionLock(pkg);
      final msg = '$e';
      if (msg.contains('23505') || msg.toLowerCase().contains('duplicate key')) {
        _say('This package already has a submission waiting for review.');
        return;
      }
      _say(msg.toLowerCase().contains('permission')
          ? 'Could not save the submission (permission denied). Make sure '
              'you are signed in with a verified account and that this '
              'package is not reserved by another developer, then try again.'
          : msg);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Edit mode: the store page changes go live at once through the server-side `update_my_app`
  /// (owner only). Only a changed APK link starts a normal update submission, with the app's current version.
  Future<void> _saveEdit() async {
    final orig = _original;
    final user = ref.read(currentUserProvider);
    final email = user?.email ?? '';
    if (user == null || user.isAnonymous || email.isEmpty) {
      _say('Sign in with your e-mail account to edit.');
      return;
    }
    if (orig == null) {
      _say('The original app could not be found.');
      return;
    }
    final name = _name.text.trim();
    if (name.length < 2) {
      _say('Enter the app name.');
      return;
    }
    if (_desc.text.trim().length < 20) {
      _say('Please write a description (at least 20 characters).');
      return;
    }
    if (_logo.isEmpty) {
      _say('Please add an app icon.');
      return;
    }
    final minShots = orig.isUpcoming ? 1 : 2;
    if (_shots.length < minShots) {
      _say('Add at least $minShots screenshot${minShots == 1 ? '' : 's'}.');
      return;
    }
    final video = _video.text.trim();
    if (video.isNotEmpty && !video.toLowerCase().startsWith('http')) {
      _say('The video link must start with https://');
      return;
    }
    final sizeText = _size.text.trim();
    AppSize? size;
    if (sizeText.isNotEmpty) {
      size = AppSize.parse(sizeText);
      if (size == null) {
        _say(AppSize.problem(sizeText) ?? 'Enter the app size like 18.5 MB.');
        return;
      }
    }
    final typed = _apk.text.trim();
    final newApk = typed.isEmpty ? '' : ApkLink.normalize(typed);
    final apkChanged = newApk.isNotEmpty && newApk != ApkLink.normalize(orig.apkUrl);
    if (apkChanged) {
      final bad = ApkLink.validate(typed);
      if (bad != null) {
        _say(bad);
        return;
      }
      if (_pendingHere(ref.read(mySubmissionsProvider).valueOrNull) != null) {
        _say('A new APK for this app is already waiting for review. Withdraw it first to send another.');
        return;
      }
    }

    setState(() {
      _busy = true;
      _msg = null;
    });
    final ds = ref.read(extraDatasourceProvider);
    try {
      await ds.updateMyApp(
        appId: orig.id,
        name: name,
        description: _desc.text.trim(),
        category: _category,
        logo: _logo,
        screenshots: List<String>.from(_shots),
        videoUrl: video,
        hasAds: _hasAds,
        size: size?.label ?? '',
        expectedRelease: orig.isUpcoming ? _release.text.trim() : '',
      );

      var note = 'Saved. Your changes are live.';
      if (apkChanged) {
        var devName = '';
        try {
          final prof = await ref
              .read(userProfileProvider(user.uid).future)
              .timeout(const Duration(seconds: 6));
          devName = prof?.bestName.trim() ?? '';
        } catch (_) {}
        if (devName.isEmpty) devName = (user.displayName ?? '').trim();
        if (devName.isEmpty) devName = email.split('@').first;
        final ts = DateTime.now().millisecondsSinceEpoch;
        await ds.saveSubmission('sub_$ts', {
          'id': 'sub_$ts',
          'name': name,
          'packageName': orig.packageName,
          'version': orig.version, // no version change needed; the APK's own version is used after the check
          'versionCode': orig.versionCode,
          'description': _desc.text.trim(),
          'developer': devName,
          'logo': _logo,
          'apkUrl': newApk,
          'screenshots': _shots.join(','),
          'category': _category,
          'size': size?.label ?? '',
          'status': 'Pending',
          'feedback': '',
          'submittedBy': email,
          'changelog': '',
          'videoUrl': video,
          'hasAds': _hasAds,
          'isUpdateSubmission': true,
          'isUpcoming': false,
          'expectedRelease': '',
        });
        var checking = false;
        if (SecurityApi.enabled) {
          try {
            await SecurityApi.process('sub_$ts');
            checking = true;
          } catch (_) {}
        }
        note = checking
            ? 'Saved. Your changes are live. The new APK link is being checked: follow it under "Your submissions".'
            : 'Saved. Your changes are live. The scanner is busy or offline, so the new APK link will be checked by itself as soon as it is back.';
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(note)));
      if (apkChanged) {
        setState(() => _msg = note);
      } else {
        context.pop();
      }
    } catch (e) {
      final m = '$e';
      if (m.contains('PGRST202')) {
        _say('Editing is not enabled on the server yet. The admin has to run docs/supabase_edit_app.sql once.');
      } else {
        // The server's own sentence ("not your app", "description must be 20-8000 characters", …).
        final server = RegExp(r'message: ([^,)]+)').firstMatch(m)?.group(1)?.trim();
        _say(server != null && server.isNotEmpty ? server : m);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _withdraw(SubmissionModel s) async {
    final ds = ref.read(extraDatasourceProvider);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ds.deleteSubmission(s.id);
      await ds.releaseSubmissionLock(s.packageName);
      messenger.showSnackBar(
          const SnackBar(content: Text('Submission withdrawn')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendly(e))));
    }
  }

  /// How many of the 7 things a good listing needs are filled in.
  int _ready() {
    var n = 0;
    if (_name.text.trim().isNotEmpty) n++;
    if (_package.text.trim().isNotEmpty) n++;
    if (_version.text.trim().isNotEmpty && (int.tryParse(_versionCode.text.trim()) ?? 0) > 0) n++;
    if (_upcoming || _apk.text.trim().startsWith('http')) n++;
    if (_logo.isNotEmpty) n++;
    if (_desc.text.trim().length >= 20) n++;
    if (_shots.isNotEmpty) n++;
    return n;
  }

  Listenable get _formChanges => Listenable.merge(
      [_name, _package, _version, _versionCode, _apk, _desc]);

  Widget _section(IconData icon, String title, String? hint, List<Widget> kids) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Pal.surface,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(.04), blurRadius: 14, offset: const Offset(0, 4))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: Pal.accent.withOpacity(.14), shape: BoxShape.circle),
            child: Icon(icon, size: 19, color: Pal.accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(color: Pal.ink, fontSize: 16.5, fontWeight: FontWeight.w800)),
              if (hint != null) Text(hint, style: TextStyle(color: Pal.sub, fontSize: 12.5)),
            ]),
          ),
        ]),
        const SizedBox(height: 14),
        ...kids,
      ]),
    );
  }

  Widget _howItWorks() {
    Widget step(IconData i, String t) => Expanded(
          child: Column(children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: Colors.white.withOpacity(.22), shape: BoxShape.circle),
              child: Icon(i, color: Colors.white, size: 21),
            ),
            const SizedBox(height: 6),
            Text(t,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700)),
          ]),
        );
    Widget arrow() => Padding(
          padding: const EdgeInsets.only(bottom: 22),
          child: Icon(Icons.chevron_right_rounded, color: Colors.white.withOpacity(.7), size: 20),
        );
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Pal.accent, Color.lerp(Pal.accent, const Color(0xFF6C5CE7), .6)!],
        ),
        boxShadow: [BoxShadow(color: Pal.accent.withOpacity(.30), blurRadius: 22, offset: const Offset(0, 10))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(_edit ? 'Edit your app' : (_isUpdate ? 'Send a new build' : 'Publish your app'),
            style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(
            _edit
                ? 'Name, description, icon, screenshots and video go live right after you save. No new version is needed. A new APK link is scanned first.'
                : 'Every APK is checked automatically: its signature, a malware scan and its permissions.',
            style: TextStyle(color: Colors.white.withOpacity(.88), fontSize: 13, height: 1.35)),
        if (!_edit) ...[
          const SizedBox(height: 16),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            step(Icons.shield_moon_rounded, 'Automatic\nscan'),
            arrow(),
            step(Icons.person_search_rounded, 'Review if\nneeded'),
            arrow(),
            step(Icons.rocket_launch_rounded, 'Live in\nDarkStore'),
          ]),
        ],
      ]),
    );
  }

  Widget _submitBar(SubmissionModel? pending) {
    return AnimatedBuilder(
      animation: _formChanges,
      builder: (context, _) {
        final ready = _ready();
        final frac = ready / 7;
        final blocked = _busy || _uploading || (pending != null && !_edit);
        return Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: BoxDecoration(
            color: Pal.surface,
            boxShadow: [BoxShadow(color: Colors.black.withOpacity(.08), blurRadius: 18, offset: const Offset(0, -4))],
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            top: false,
            child: Row(children: [
              SizedBox(
                width: 46,
                height: 46,
                child: Stack(alignment: Alignment.center, children: [
                  TweenAnimationBuilder<double>(
                    tween: Tween(end: frac),
                    duration: const Duration(milliseconds: 450),
                    curve: Curves.easeOutCubic,
                    builder: (context, v, _) => CircularProgressIndicator(
                      value: v,
                      strokeWidth: 4,
                      color: frac >= 1 ? const Color(0xFF22C55E) : Pal.accent,
                      backgroundColor: Pal.line,
                    ),
                  ),
                  Text('$ready/7',
                      style: TextStyle(color: Pal.ink, fontSize: 11.5, fontWeight: FontWeight.w800)),
                ]),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: FilledButton(
                  onPressed: blocked ? null : (_edit ? _saveEdit : _submit),
                  style: FilledButton.styleFrom(
                    backgroundColor: Pal.accentFill,
                    minimumSize: const Size.fromHeight(50),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  ),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: _busy
                        ? const SizedBox(
                            key: ValueKey('busy'),
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                        : Row(
                            key: const ValueKey('go'),
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(_edit ? Icons.save_rounded : Icons.send_rounded, size: 18),
                              const SizedBox(width: 8),
                              Text(_edit
                                  ? 'Save changes'
                                  : (pending != null ? 'Waiting for the current review' : 'Submit for review')),
                            ],
                          ),
                  ),
                ),
              ),
            ]),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final subs = ref.watch(mySubmissionsProvider);
    if (_isUpdate && !_prefilled) {
      final apps = ref.watch(allAppsProvider).valueOrNull;
      final match = apps?.where((a) => a.id == widget.updateAppId);
      if (match != null && match.isNotEmpty) _prefill(match.first);
    }
    final locked = _isUpdate;
    final pending = _pendingHere(subs.valueOrNull);
    final flags = ref.watch(featureFlagsProvider).valueOrNull;
    if (flags != null && !flags.allows('submit', ref.watch(currentUserProvider)?.uid)) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0),
        body: StoreBackground(child: FeatureOffView(message: flags.offMessage, icon: Icons.upload_file_rounded)),
      );
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: StoreBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                      onPressed: () => context.safeBack(),
                      icon: const Icon(Icons.arrow_back_ios_new, size: 20),
                    ),
                    Text(
                      _edit ? 'Edit app' : (_isUpdate ? 'Update app' : 'Add new app'),
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  children: [
                    Reveal(id: 'submit-hero', index: 0, child: _howItWorks()),
                    const SizedBox(height: 14),
                    if (pending != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          SecurityStatusCard(sub: pending, onWithdraw: () => _withdraw(pending)),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
                            child: Text(
                                'You can send another update after this one is published or rejected, or withdraw it to change it.',
                                style: TextStyle(color: Pal.sub, fontSize: 12.5)),
                          ),
                        ]),
                      ),
                    Reveal(
                      id: 'submit-sec-3',
                      index: 3,
                      child: _section(
                          Icons.cloud_download_rounded,
                          _edit ? 'APK link' : 'Download',
                          _edit ? 'Change it only to publish a new build. It is scanned first.' : 'We fetch and scan this file', [
                        _field(_apk,
                            _upcoming ? 'APK download link (optional for upcoming)' : 'APK download link (https://…)'),
                        ApkLinkPanel(
                          controller: _apk,
                          onSizeMb: (mb) {
                            if (_size.text.trim().isEmpty) {
                              setState(() => _size.text = '${mb.toStringAsFixed(1)} MB');
                            }
                          },
                        ),
                        if (!_edit && kSecurityApi.isNotEmpty)
                          ApkReaderCard(
                            hasLink: _apk.text.trim().isNotEmpty && ApkLink.validate(_apk.text.trim()) == null,
                            reading: _reading,
                            error: _inspError,
                            offline: _inspOffline,
                            result: _insp,
                            warnings: _inspWarnings,
                            filled: _filled,
                            onRead: () => unawaited(_readApk()),
                            onApplyAll: () {
                              final r = _insp;
                              if (r != null) _applyInspection(r, overwrite: true);
                            },
                          ),
                        Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                              color: Pal.accent.withOpacity(.08), borderRadius: BorderRadius.circular(14)),
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Icon(Icons.info_outline_rounded, size: 18, color: Pal.accent),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                  'Direct links only: a GitHub release, a Google Drive file or a Dropbox file shared with "anyone with the link" (share links are converted for you). Download pages such as MediaFire or APKPure cannot be scanned. Maximum size $kMaxApkMb MB.',
                                  style: TextStyle(color: Pal.sub, fontSize: 12.5, height: 1.35)),
                            ),
                          ]),
                        ),
                        _sizeRow(),
                        if (_upcoming) _field(_release, 'Expected release (e.g. Dec 2026)'),
                      ]),
                    ),
                    Reveal(
                      id: 'submit-sec-1',
                      index: 1,
                      child: _section(Icons.apps_rounded, 'App identity', 'How people will find it', [
                        _imageRow(),
                        _field(_name, 'App name'),
                        _field(_package, 'Package name (com.example.app)', enabled: !locked),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: DropdownButtonFormField<String>(
                            value: _category,
                            decoration: _deco('Category'),
                            items: [
                              for (final c in _kCategories)
                                DropdownMenuItem(value: c, child: Text(c)),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _category = v);
                            },
                          ),
                        ),
                      ]),
                    ),
                    if (!_edit)
                    Reveal(
                      id: 'submit-sec-2',
                      index: 2,
                      child: _section(Icons.numbers_rounded, 'Version', 'Must match the APK exactly', [
                        Row(children: [
                          Expanded(child: _field(_version, 'Version name')),
                          const SizedBox(width: 10),
                          Expanded(child: _field(_versionCode, 'Version code', number: true)),
                        ]),
                        _upcomingCard(),
                      ]),
                    ),
                    Reveal(
                      id: 'submit-sec-4',
                      index: 4,
                      child: _section(Icons.storefront_rounded, 'Store page', 'What people see before installing', [
                        _field(_desc, 'Description', maxLines: 4),
                        if (_isUpdate && !_edit) _field(_changelog, "What's new in this version", maxLines: 3),
                        _field(_video, 'Video link (YouTube, optional)'),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Contains ads'),
                          value: _hasAds,
                          onChanged: (v) => setState(() => _hasAds = v),
                        ),
                        const SizedBox(height: 4),
                        const Text('Screenshots', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                        const SizedBox(height: 2),
                        Text('Select several at once. Portrait and landscape both work.',
                            style: TextStyle(fontSize: 12, color: Pal.sub)),
                        const SizedBox(height: 8),
                        _shotsRow(),
                      ]),
                    ),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 250),
                      alignment: Alignment.topCenter,
                      child: _msg == null
                          ? const SizedBox(width: double.infinity)
                          : Container(
                              margin: const EdgeInsets.only(bottom: 14),
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                  color: Pal.accent.withOpacity(.10), borderRadius: BorderRadius.circular(16)),
                              child: Text(_msg!, style: TextStyle(color: Pal.ink, height: 1.35)),
                            ),
                    ),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(4, 8, 0, 10),
                      child: Text('Your submissions',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                    ),
                    subs.when(
                      loading: () => const LinearProgressIndicator(),
                      error: (e, _) => Text(friendly(e)),
                      data: _submissionList,
                    ),
                  ],
                ),
              ),
              _submitBar(pending),
            ],
          ),
        ),
      ),
    );
  }

  /// Size field + "Detect" (reads it from the APK link).
  Widget _sizeRow() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: _size,
                  keyboardType: TextInputType.text,
                  decoration: _deco(_upcoming
                      ? 'App size (optional until released)'
                      : 'App size (e.g. 18.5 MB)'),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                height: 56,
                child: OutlinedButton.icon(
                  onPressed: _detecting ? null : _detectSize,
                  icon: _detecting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.auto_fix_high_rounded, size: 18),
                  label: Text(_detecting ? 'Checking' : 'Detect'),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: 6, top: 4),
            child: Text(
                'Users see this before they download. Use the size of the APK '
                'file: a number with MB, KB or GB.',
                style: TextStyle(fontSize: 12, color: Pal.sub)),
          ),
        ],
      ),
    );
  }

  Widget _upcomingCard() {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: _upcoming ? const Color(0xFF9C27B0).withOpacity(0.10) : Pal.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: _upcoming ? const Color(0xFF9C27B0) : Pal.line),
      ),
      child: SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        secondary: const Icon(Icons.rocket_launch_rounded,
            color: Color(0xFF9C27B0)),
        title: const Text('Upcoming app',
            style: TextStyle(fontWeight: FontWeight.w700)),
        subtitle: const Text(
            'Not released yet. Shown as "Coming soon" so users can '
            'pre-register. The APK link is optional.',
            style: TextStyle(fontSize: 12)),
        value: _upcoming,
        onChanged: (v) => setState(() => _upcoming = v),
      ),
    );
  }

  Widget _imageRow() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: _uploading ? null : _pickLogo,
            child: Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: Pal.surface,
                borderRadius: BorderRadius.circular(18),
                image: _logo.startsWith('http')
                    ? DecorationImage(
                        image: CachedNetworkImageProvider(_logo), fit: BoxFit.cover)
                    : null,
              ),
              child: _logo.startsWith('http')
                  ? null
                  : Icon(Icons.add_photo_alternate_outlined,
                      color: Pal.accent),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              _uploading ? 'Uploading…' : 'Tap to set the app icon (square)',
              style: TextStyle(color: Pal.sub),
            ),
          ),
        ],
      ),
    );
  }

  Widget _shotsRow() {
    return SizedBox(
      height: 120,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (var i = 0; i < _shots.length; i++)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Stack(
                children: [
                  AdaptiveShot(_shots[i], height: 120, radius: 12),
                  Positioned(
                    top: 0,
                    right: 0,
                    child: InkWell(
                      onTap: () => setState(() => _shots.removeAt(i)),
                      child: const CircleAvatar(
                        radius: 11,
                        backgroundColor: Colors.black54,
                        child:
                            Icon(Icons.close, size: 14, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (_shots.length < _kMaxScreenshots)
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _uploading ? null : _addShot,
              child: Container(
                width: 70,
                height: 120,
                decoration: BoxDecoration(
                  color: Pal.surface,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: _uploading
                    ? const Center(
                        child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2)))
                    : Icon(Icons.add, color: Pal.accent),
              ),
            ),
        ],
      ),
    );
  }

  Widget _submissionList(List<SubmissionModel> list) {
    if (list.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Center(
          child: Column(children: [
            const DsIconBadge(Icons.inbox_outlined, size: 56),
            const SizedBox(height: Sp.md),
            Text(ref.tr('ui_sub_none'), style: Ty.body),
          ]),
        ),
      );
    }
    return Column(
      children: [
        for (var i = 0; i < list.length; i++)
          Padding(
            key: ValueKey(list[i].id),
            padding: const EdgeInsets.only(bottom: 12),
            child: Reveal(
              id: 'submit-card-${list[i].id}',
              index: i,
              child: SecurityStatusCard(
                sub: list[i],
                compact: true,
                onWithdraw: list[i].isPending ? () => _withdraw(list[i]) : null,
              ),
            ),
          ),
      ],
    );
  }

  InputDecoration _deco(String hint) => InputDecoration(
        hintText: hint,
        labelText: hint,
        filled: true,
        fillColor: Pal.field,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      );

  Widget _field(
    TextEditingController c,
    String hint, {
    int maxLines = 1,
    bool enabled = true,
    bool number = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: c,
        maxLines: maxLines,
        enabled: enabled,
        keyboardType: number ? TextInputType.number : null,
        decoration: _deco(hint),
      ),
    );
  }
}

