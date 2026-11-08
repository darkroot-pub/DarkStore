import 'package:flutter/foundation.dart';

/// Matches Kotlin ShareLinks.kt
class ShareLinks {
  static const shareBaseUrl = 'https://darkrootstore.vercel.app/';
  static final _safeId = RegExp(r'^[A-Za-z0-9_.\-]{1,120}$');
  static final _inviteCode = RegExp(r'^[A-Z0-9]{8}$');

  static String webLink(String appId) =>
      '${shareBaseUrl.trimRight().replaceAll(RegExp(r'/+$'), '')}/app.html?id=${Uri.encodeComponent(appId)}';

  static String inviteLink(String code) =>
      '${shareBaseUrl.trimRight().replaceAll(RegExp(r'/+$'), '')}/invite.html?ref=${Uri.encodeComponent(code)}';

  static String shareText(String appName, String appId) =>
      'Check out $appName on DarkRoot Store:\n${webLink(appId)}';

  /// darkstore://app/<id> or https://darkrootstore.vercel.app/app.html?id=
  static String? parseAppId(Uri? uri) {
    if (uri == null) return null;
    String? id;
    if (uri.scheme.toLowerCase() == 'darkstore' &&
        (uri.host.toLowerCase() == 'app')) {
      id = uri.pathSegments.isNotEmpty ? uri.pathSegments.first : null;
      id ??= uri.queryParameters['id'];
    } else if (uri.scheme.toLowerCase() == 'https' &&
        uri.host.toLowerCase() == 'darkrootstore.vercel.app') {
      id = uri.queryParameters['id'];
    }
    id = id?.trim();
    if (id != null && _safeId.hasMatch(id)) return id;
    return null;
  }

  static String? parseInviteCode(Uri? uri) {
    if (uri == null) return null;
    String? raw;
    if (uri.scheme.toLowerCase() == 'darkstore' &&
        uri.host.toLowerCase() == 'invite') {
      raw = uri.pathSegments.isNotEmpty ? uri.pathSegments.first : null;
    } else if (uri.scheme == 'https' &&
        uri.host.toLowerCase() == 'darkrootstore.vercel.app' &&
        uri.path.contains('invite')) {
      raw = uri.queryParameters['ref'];
    }
    raw = raw?.trim().toUpperCase();
    if (raw != null && _inviteCode.hasMatch(raw)) return raw;
    return null;
  }
}
