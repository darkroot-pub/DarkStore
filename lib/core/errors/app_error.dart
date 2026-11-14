import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart' show DioException, DioExceptionType;
import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuthException;
import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:flutter/services.dart' show PlatformException;
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart' as sbx
    show AuthException, PostgrestException, StorageException;

import '../l10n/l10n.dart';
import '../services/net_service.dart';
import '../services/security_api.dart' show SecurityApiException;
import 'app_exception.dart' as ax;

/// What went wrong, in terms a person can act on.
enum ErrorKind {
  offline, // no internet
  unreachable, // internet works, our server does not answer
  timeout,
  server,
  auth, // session expired / must sign in
  denied,
  notFound,
  rateLimited,
  invalid, // bad input or a rule that says no
  storage, // phone storage
  data, // answer could not be read
  cancelled,
  unknown,
}

/// A failure turned into plain words. [message] is safe to show; [detail] is the
/// technical text for a "Details" section (never shown by default).
class AppErrorInfo {
  final ErrorKind kind;
  final String title;
  final String message;
  final String detail;

  const AppErrorInfo(this.kind, this.title, this.message, this.detail);

  /// Worth offering a Retry button and retrying by itself when the internet returns.
  bool get retryable =>
      kind == ErrorKind.offline ||
      kind == ErrorKind.unreachable ||
      kind == ErrorKind.timeout ||
      kind == ErrorKind.server ||
      kind == ErrorKind.rateLimited ||
      kind == ErrorKind.unknown ||
      kind == ErrorKind.data;

  /// The user stopped it on purpose: show nothing.
  bool get isCancel => kind == ErrorKind.cancelled;
}

/// Short plain message for a snackbar or toast: `friendly(e)`.
String friendly(Object? error) => describeError(error).message;

/// True when [error] means "the phone has no usable connection to the server".
bool isNetworkError(Object? error) {
  final k = describeError(error).kind;
  return k == ErrorKind.offline || k == ErrorKind.unreachable || k == ErrorKind.timeout;
}

const _offlineMarks = [
  'failed host lookup',
  'socketexception',
  'network is unreachable',
  'connection refused',
  'connection reset',
  'connection closed',
  'connection abort',
  'no address associated',
  'clientexception',
  'handshakeexception',
  'software caused connection',
  'broken pipe',
];

bool _looksOffline(String t) {
  final l = t.toLowerCase();
  return _offlineMarks.any(l.contains);
}

String _clip(String t, [int n = 400]) => t.length <= n ? t : '${t.substring(0, n)}…';

AppErrorInfo _make(ErrorKind k, String detail, {String? message}) {
  String t(String key) => tr(key);
  switch (k) {
    case ErrorKind.offline:
      return AppErrorInfo(k, t('err_offline_t'), message ?? t('err_offline_m'), detail);
    case ErrorKind.unreachable:
      return AppErrorInfo(k, t('err_unreach_t'), message ?? t('err_unreach_m'), detail);
    case ErrorKind.timeout:
      return AppErrorInfo(k, t('err_timeout_t'), message ?? t('err_timeout_m'), detail);
    case ErrorKind.server:
      return AppErrorInfo(k, t('err_server_t'), message ?? t('err_server_m'), detail);
    case ErrorKind.auth:
      return AppErrorInfo(k, t('err_auth_t'), message ?? t('err_auth_m'), detail);
    case ErrorKind.denied:
      return AppErrorInfo(k, t('err_denied_t'), message ?? t('err_denied_m'), detail);
    case ErrorKind.notFound:
      return AppErrorInfo(k, t('err_notfound_t'), message ?? t('err_notfound_m'), detail);
    case ErrorKind.rateLimited:
      return AppErrorInfo(k, t('err_rate_t'), message ?? t('err_rate_m'), detail);
    case ErrorKind.invalid:
      return AppErrorInfo(k, t('err_invalid_t'), message ?? t('err_invalid_m'), detail);
    case ErrorKind.storage:
      return AppErrorInfo(k, t('err_storage_t'), message ?? t('err_storage_m'), detail);
    case ErrorKind.data:
      return AppErrorInfo(k, t('err_data_t'), message ?? t('err_data_m'), detail);
    case ErrorKind.cancelled:
      return AppErrorInfo(k, t('err_cancel_m'), message ?? t('err_cancel_m'), detail);
    case ErrorKind.unknown:
      return AppErrorInfo(k, t('err_unknown_t'), message ?? t('err_unknown_m'), detail);
  }
}

/// "Internet is gone" or "our server is not answering", depending on what the phone knows.
AppErrorInfo _noConnection(String detail) =>
    _make(Net.isOnline ? ErrorKind.unreachable : ErrorKind.offline, detail);

AppErrorInfo _byStatus(int code, String detail) {
  if (code == 401) return _make(ErrorKind.auth, detail);
  if (code == 403) return _make(ErrorKind.denied, detail);
  if (code == 404 || code == 410) return _make(ErrorKind.notFound, detail);
  if (code == 408 || code == 504) return _make(ErrorKind.timeout, detail);
  if (code == 429) return _make(ErrorKind.rateLimited, detail);
  if (code >= 500) return _make(ErrorKind.server, detail);
  return _make(ErrorKind.invalid, detail);
}

AppErrorInfo _postgrest(sbx.PostgrestException e, String detail) {
  final code = (e.code ?? '').toString();
  final msg = e.message;
  final low = msg.toLowerCase();
  if (_looksOffline(msg)) return _noConnection(detail);
  if (code == 'PGRST301' || code == 'PGRST303' || low.contains('jwt')) {
    return _make(ErrorKind.auth, detail);
  }
  if (code == '42501' || low.contains('permission denied') || low.contains('row-level security')) {
    return _make(ErrorKind.denied, detail);
  }
  if (code == '57014') return _make(ErrorKind.timeout, detail);
  if (code == 'PGRST116') return _make(ErrorKind.notFound, detail);
  if (code == '23505') {
    return _make(ErrorKind.invalid, detail, message: 'This already exists.');
  }
  // A rule written in our own database functions (RAISE EXCEPTION) is already a
  // sentence meant for people: show it as it is.
  if (code == 'P0001' && msg.trim().isNotEmpty && msg.length <= 200) {
    return _make(ErrorKind.invalid, detail, message: msg.trim());
  }
  final n = int.tryParse(code);
  if (n != null && n >= 400) return _byStatus(n, detail);
  if (code.startsWith('PGRST') || code.startsWith('XX') || code.startsWith('53') || code.startsWith('08')) {
    return _make(ErrorKind.server, detail);
  }
  return _make(ErrorKind.unknown, detail);
}

AppErrorInfo _firebaseAuth(FirebaseAuthException e, String detail) {
  switch (e.code) {
    case 'network-request-failed':
      return _noConnection(detail);
    case 'too-many-requests':
      return _make(ErrorKind.rateLimited, detail);
    case 'user-not-found':
    case 'wrong-password':
    case 'invalid-credential':
    case 'invalid-login-credentials':
      return _make(ErrorKind.invalid, detail, message: tr('err_wrongpw_m'));
    case 'email-already-in-use':
      return _make(ErrorKind.invalid, detail, message: tr('err_emailused_m'));
    case 'weak-password':
      return _make(ErrorKind.invalid, detail, message: tr('err_weakpw_m'));
    case 'invalid-email':
      return _make(ErrorKind.invalid, detail, message: tr('err_bademail_m'));
    case 'user-disabled':
      return _make(ErrorKind.denied, detail, message: tr('err_disabled_m'));
    case 'requires-recent-login':
    case 'user-token-expired':
    case 'invalid-user-token':
      return _make(ErrorKind.auth, detail);
    case 'popup-closed-by-user':
    case 'cancelled-popup-request':
    case 'web-context-canceled':
      return _make(ErrorKind.cancelled, detail);
    default:
      return _make(ErrorKind.unknown, detail);
  }
}

AppErrorInfo _firebase(FirebaseException e, String detail) {
  switch (e.code) {
    case 'unavailable':
    case 'network-error':
      return _noConnection(detail);
    case 'permission-denied':
    case 'unauthorized':
      return _make(ErrorKind.denied, detail);
    case 'unauthenticated':
      return _make(ErrorKind.auth, detail);
    case 'object-not-found':
    case 'not-found':
      return _make(ErrorKind.notFound, detail);
    case 'quota-exceeded':
    case 'retry-limit-exceeded':
      return _make(ErrorKind.server, detail);
    case 'canceled':
    case 'cancelled':
      return _make(ErrorKind.cancelled, detail);
    case 'deadline-exceeded':
      return _make(ErrorKind.timeout, detail);
    default:
      return _looksOffline('${e.message}') ? _noConnection(detail) : _make(ErrorKind.unknown, detail);
  }
}

AppErrorInfo _dio(DioException e, String detail) {
  final t = e.type;
  if (t == DioExceptionType.connectionTimeout ||
      t == DioExceptionType.sendTimeout ||
      t == DioExceptionType.receiveTimeout) {
    return _make(ErrorKind.timeout, detail);
  }
  if (t == DioExceptionType.cancel) return _make(ErrorKind.cancelled, detail);
  if (t == DioExceptionType.connectionError || e.error is SocketException) {
    return _noConnection(detail);
  }
  if (t == DioExceptionType.badResponse) {
    return _byStatus(e.response?.statusCode ?? 0, detail);
  }
  if (e.error is FileSystemException) return _make(ErrorKind.storage, detail);
  return _looksOffline('${e.error}') ? _noConnection(detail) : _make(ErrorKind.unknown, detail);
}

/// Turns any exception into an [AppErrorInfo]. Never throws; always returns words a
/// person can read (the raw text only goes into [AppErrorInfo.detail]).
AppErrorInfo describeError(Object? error) {
  if (error == null) return _make(ErrorKind.unknown, '');
  if (error is AppErrorInfo) return error;
  final detail = _clip('${error.runtimeType}: $error');
  try {
    // our own security service
    if (error is SecurityApiException) {
      if (error.status == 0) return _noConnection(detail);
      final i = _byStatus(error.status, detail);
      return (i.kind == ErrorKind.invalid || i.kind == ErrorKind.unknown) &&
              error.message.trim().isNotEmpty &&
              error.message.length <= 200
          ? _make(ErrorKind.invalid, detail, message: error.message.trim())
          : i;
    }
    // our own exceptions: the message was written for people
    if (error is ax.AppException) {
      final k = error is ax.NetworkException
          ? (Net.isOnline ? ErrorKind.unreachable : ErrorKind.offline)
          : error is ax.AuthException
              ? ErrorKind.auth
              : error is ax.PermissionException
                  ? ErrorKind.denied
                  : error is ax.DataException
                      ? ErrorKind.data
                      : ErrorKind.unknown;
      const defaults = {
        'Network error',
        'Authentication error',
        'Data error',
        'Download failed',
        'Permission denied',
      };
      final m = error.message.trim();
      return _make(k, detail, message: m.isEmpty || defaults.contains(m) ? null : m);
    }
    if (error is DioException) return _dio(error, detail);
    if (error is sbx.PostgrestException) return _postgrest(error, detail);
    if (error is sbx.AuthException) {
      final sc = int.tryParse('${error.statusCode}') ?? 0;
      if (_looksOffline(error.message)) return _noConnection(detail);
      if (sc == 429) return _make(ErrorKind.rateLimited, detail);
      return _make(ErrorKind.auth, detail);
    }
    if (error is sbx.StorageException) {
      final sc = int.tryParse('${error.statusCode}') ?? 0;
      if (_looksOffline(error.message)) return _noConnection(detail);
      return sc == 0 ? _make(ErrorKind.unknown, detail) : _byStatus(sc, detail);
    }
    if (error is FirebaseAuthException) return _firebaseAuth(error, detail);
    if (error is FirebaseException) return _firebase(error, detail);
    if (error is PlatformException) {
      final c = error.code.toLowerCase();
      if (c.contains('network')) return _noConnection(detail);
      if (c.contains('cancel') || c == 'sign_in_canceled') return _make(ErrorKind.cancelled, detail);
      if (_looksOffline('${error.message}')) return _noConnection(detail);
      return _make(ErrorKind.unknown, detail);
    }
    if (error is TimeoutException) return _make(ErrorKind.timeout, detail);
    if (error is SocketException || error is HandshakeException || error is http.ClientException) {
      return _noConnection(detail);
    }
    if (error is HttpException || error is WebSocketException) return _noConnection(detail);
    if (error is FileSystemException) return _make(ErrorKind.storage, detail);
    if (error is FormatException || error is TypeError) return _make(ErrorKind.data, detail);
    if (error is String) {
      final t = error.trim();
      if (_looksOffline(t)) return _noConnection(detail);
      if (t.isNotEmpty && t.length <= 160) return _make(ErrorKind.invalid, detail, message: t);
    }
    final text = '$error';
    if (_looksOffline(text)) return _noConnection(detail);
    // throw Exception('Some sentence for people') in our own code
    if (error is Exception && text.startsWith('Exception: ')) {
      final t = text.substring(11).trim();
      if (t.isNotEmpty && t.length <= 160 && !t.contains('\n')) {
        return _make(ErrorKind.invalid, detail, message: t);
      }
    }
  } catch (_) {
    // describing must never fail
  }
  return _make(ErrorKind.unknown, detail);
}
