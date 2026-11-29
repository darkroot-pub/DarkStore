import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/models/notice_model.dart';
import '../../features/notifications/presentation/screens/notifications_screen.dart';
import '../../navigation/app_router.dart';
import '../../widgets/event_popup.dart';
import '../utils/providers.dart';
import 'event_service.dart';
import 'onboarding_gate.dart';
import 'suspension_gate.dart';

/// One place that decides where a tapped notification goes.
///
///   chat              -> that conversation
///   new_app/app_update-> that app's page (update:<package> is resolved)
///   event             -> the launch-event popup
///   announcement, submission_status, anything with text -> a popup
///   nothing usable    -> the Notifications page
///
/// A tap that arrives while the app is still starting (splash / login) is
/// kept and opened as soon as the home screen is showing, so it is never lost.
class NotificationRouter {
  static Map<String, dynamic>? _pending;
  static String _lastKey = '';
  static DateTime _lastAt = DateTime(2000);
  static bool _inited = false;

  static void init() {
    if (_inited) return;
    _inited = true;
    appRouter.routerDelegate.addListener(_flush);
  }

  static void handle(Map<String, dynamic> data) {
    final key = '${data['type']}|${data['id']}|${data['chatId']}|${data['targetAppId']}';
    final now = DateTime.now();
    if (key == _lastKey && now.difference(_lastAt) < const Duration(seconds: 3)) return;
    _lastKey = key;
    _lastAt = now;
    _pending = data;
    _flush();
  }

  static bool get _ready {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null || u.isAnonymous) return false;
    try {
      // Do not consume taps while the guide, login or suspension page is up:
      // any route we push would be redirected away and the notice lost.
      const notReady = {
        '/', '/splash', '/onboarding', '/login', '/verify-email', '/suspended'
      };
      final p = appRouter.routerDelegate.currentConfiguration.uri.path;
      if (p.isEmpty || notReady.contains(p)) return false;
      if (!OnboardingGate.completed.value) return false;
      if (SuspensionGate.suspended.value) return false;
      return true;
    } catch (_) {
      return false;
    }
  }

  static void _flush() {
    if (_pending == null || !_ready) return;
    final d = _pending!;
    _pending = null;
    WidgetsBinding.instance.addPostFrameCallback((_) => _run(d));
  }

  static String _s(Object? v) => v?.toString() ?? '';

  static Future<void> _run(Map<String, dynamic> d) async {
    try {
      final ctx = rootNavigatorKey.currentContext;
      if (ctx == null) return;
      final type = _s(d['type']).toLowerCase();
      final chatId = _s(d['chatId']);

      if (SuspensionGate.isSuspensionNotice(type, _s(d['title']))) {
        await SuspensionGate.check(); // the router then shows the dedicated /suspended page
        return;
      }

      if (type == 'chat' || (type.isEmpty && chatId.isNotEmpty)) {
        final q = <String, String>{
          if (_s(d['senderUid']).isNotEmpty) 'uid': _s(d['senderUid']),
          if (_s(d['senderName']).isNotEmpty) 'name': _s(d['senderName']),
          if (_s(d['senderPhoto']).isNotEmpty) 'photo': _s(d['senderPhoto']),
        };
        appRouter.push(Uri(path: '/conversation/$chatId', queryParameters: q.isEmpty ? null : q).toString());
        return;
      }

      if (type.contains('event')) {
        final e = await EventService.instance.fetchOpenEvent();
        final c = rootNavigatorKey.currentContext;
        if (e != null && c != null && c.mounted) {
          await showEventPopup(c, e);
        } else {
          appRouter.push('/notifications');
        }
        return;
      }

      if (type == 'auction') {
        appRouter.push('/auction');
        return;
      }

      final appId = await _resolveApp(ctx, d);
      if (type == 'new_app' || type == 'app_update' || type == 'app') {
        appRouter.push(appId != null ? '/app/$appId' : '/notifications');
        return;
      }

      final n = NoticeModel(
        id: _s(d['id']),
        title: _s(d['title']).isNotEmpty ? _s(d['title']) : _s(d['senderName']),
        message: _s(d['message']).isNotEmpty ? _s(d['message']) : _s(d['body']),
        imageUrl: _s(d['imageUrl']).isNotEmpty ? _s(d['imageUrl']) : _s(d['bannerUrl']),
        targetAppId: appId ?? '',
        timestamp: int.tryParse(_s(d['timestamp'])) ?? 0,
      );
      final c = rootNavigatorKey.currentContext;
      if (c == null || !c.mounted) return;
      if (n.title.isEmpty && n.message.isEmpty) {
        appRouter.push('/notifications');
      } else {
        await showNoticeDialog(c, n);
      }
    } catch (e) {
      debugPrint('NotificationRouter: $e');
    }
  }

  /// app id for `targetAppId` / `appId`; `update:<package>` is looked up by
  /// package name; `all` / `submission:*` mean "no app".
  static Future<String?> _resolveApp(BuildContext ctx, Map<String, dynamic> d) async {
    var t = _s(d['appId']).isNotEmpty ? _s(d['appId']) : _s(d['targetAppId']);
    if (t.isEmpty || t == 'all' || t.startsWith('submission:')) return null;
    if (!t.startsWith('update:')) return t;
    final pkg = t.substring(7);
    try {
      final apps = await ProviderScope.containerOf(ctx).read(appsProvider.future).timeout(const Duration(seconds: 6));
      for (final a in apps) {
        if (a.packageName == pkg) return a.id;
      }
    } catch (_) {}
    return null;
  }
}
