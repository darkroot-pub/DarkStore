import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import 'security_details.dart';
export 'security_details.dart';

/// Address of the DarkStore Security Backend (set at build time):
///   flutter build apk --dart-define=SECURITY_API=https://security.yourdomain.com
/// Empty = the security status feature is switched off and the app behaves as before.
const String kSecurityApi = String.fromEnvironment('SECURITY_API', defaultValue: '');

class SecurityApiException implements Exception {
  final int status; // HTTP status, 0 = no answer
  final String code;
  final String message;
  const SecurityApiException(this.status, this.code, this.message);
  @override
  String toString() => message;
}

/// Every state the backend reports (see FRONTEND_INTEGRATION.md, section 3).
enum SecState {
  notStarted,
  received,
  downloading,
  analyzing,
  virusTotal,
  quarantined,
  approved,
  publishing,
  published,
  publishFailed,
  rejected,
  scanFailed,
  unknown,
}

SecState parseSecState(String? s) {
  switch ((s ?? '').toUpperCase()) {
    case 'NOT_STARTED':
      return SecState.notStarted;
    case 'RECEIVED':
      return SecState.received;
    case 'DOWNLOADING':
      return SecState.downloading;
    case 'ANALYZING':
      return SecState.analyzing;
    case 'VIRUSTOTAL_PENDING':
      return SecState.virusTotal;
    case 'QUARANTINED':
      return SecState.quarantined;
    case 'APPROVED':
      return SecState.approved;
    case 'PUBLISHING':
      return SecState.publishing;
    case 'PUBLISHED':
      return SecState.published;
    case 'PUBLISH_FAILED':
      return SecState.publishFailed;
    case 'REJECTED':
      return SecState.rejected;
    case 'SCAN_FAILED':
      return SecState.scanFailed;
    default:
      return SecState.unknown;
  }
}

extension SecStateX on SecState {
  /// Nothing more will change by itself (rescan / admin action restarts it).
  bool get isTerminal =>
      this == SecState.published ||
      this == SecState.rejected ||
      this == SecState.scanFailed ||
      this == SecState.publishFailed;

  bool get isFailure =>
      this == SecState.rejected ||
      this == SecState.scanFailed ||
      this == SecState.publishFailed;

  /// The owner may ask for a new check (backend rules still apply).
  bool get canRescan =>
      this == SecState.rejected ||
      this == SecState.quarantined ||
      this == SecState.scanFailed;
}

String _s(dynamic v) => v?.toString() ?? '';
int _i(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
DateTime? _d(dynamic v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();
List<String> _list(dynamic v) =>
    v is List ? [for (final e in v) '$e'] : const <String>[];

class SecurityStatus {
  final String submissionId;
  final SecState state;
  final String decision;
  final String summary;
  final List<String> reasons;
  final DateTime? updatedAt;
  final String releaseTag;
  final String releaseUrl;
  const SecurityStatus({
    required this.submissionId,
    required this.state,
    this.decision = '',
    this.summary = '',
    this.reasons = const [],
    this.updatedAt,
    this.releaseTag = '',
    this.releaseUrl = '',
  });

  factory SecurityStatus.fromJson(Map<String, dynamic> j) {
    final rel = j['release'];
    return SecurityStatus(
      submissionId: _s(j['submission_id']),
      state: parseSecState(_s(j['status'])),
      decision: _s(j['decision']),
      summary: _s(j['summary']),
      reasons: _list(j['reasons']),
      updatedAt: _d(j['updated_at']),
      releaseTag: rel is Map ? _s(rel['tag']) : '',
      releaseUrl: rel is Map ? _s(rel['download_url']) : '',
    );
  }
}

class SecCheck {
  final String code;
  final String message;
  final String severity;
  const SecCheck(this.code, this.message, this.severity);
}

/// Developer view of `GET /submissions/{id}/report`.
class SecurityReport {
  final SecurityStatus status;
  final List<SecCheck> failedChecks;
  final String packageName;
  final String versionName;
  final int versionCode;
  final String apkSha256;
  final bool? signatureVerified;
  final Map<String, bool?> signatureSchemes;
  final String vtStatus;
  final int vtMalicious;
  final int vtSuspicious;
  final int vtTotal;
  final String vtUrl;
  final String permissionRisk;
  final DateTime? completedAt;

  /// The full read-out (every check, app facts, permissions, certificate, scan, timeline); null on older backends.
  final SecurityDetails? details;

  const SecurityReport({
    required this.status,
    this.failedChecks = const [],
    this.packageName = '',
    this.versionName = '',
    this.versionCode = 0,
    this.apkSha256 = '',
    this.signatureVerified,
    this.signatureSchemes = const {},
    this.vtStatus = '',
    this.vtMalicious = 0,
    this.vtSuspicious = 0,
    this.vtTotal = 0,
    this.vtUrl = '',
    this.permissionRisk = '',
    this.completedAt,
    this.details,
  });

  factory SecurityReport.fromJson(Map<String, dynamic> j) {
    final sig = j['signature'];
    final vt = j['virustotal'];
    final schemes = <String, bool?>{};
    bool? verified;
    if (sig is Map) {
      verified = sig['verified'] is bool ? sig['verified'] as bool : null;
      final sc = sig['schemes'];
      if (sc is Map) {
        sc.forEach((k, v) => schemes['$k'] = v is bool ? v : null);
      }
    }
    return SecurityReport(
      status: SecurityStatus.fromJson(j),
      failedChecks: [
        if (j['failed_checks'] is List)
          for (final c in j['failed_checks'] as List)
            if (c is Map) SecCheck(_s(c['code']), _s(c['message']), _s(c['severity']))
      ],
      packageName: _s(j['package_name']),
      versionName: _s(j['version_name']),
      versionCode: _i(j['version_code']),
      apkSha256: _s(j['apk_sha256']),
      signatureVerified: verified,
      signatureSchemes: schemes,
      vtStatus: vt is Map ? _s(vt['status']) : '',
      vtMalicious: vt is Map ? _i(vt['malicious']) : 0,
      vtSuspicious: vt is Map ? _i(vt['suspicious']) : 0,
      vtTotal: vt is Map ? _i(vt['total_engines']) : 0,
      vtUrl: vt is Map ? _s(vt['report_url']) : '',
      permissionRisk: _s(j['permission_risk']),
      completedAt: _d(j['completed_at']),
      details: j['details'] is Map
          ? SecurityDetails.fromJson(Map<String, dynamic>.from(j['details'] as Map))
          : null,
    );
  }

  /// Which pipeline step a failure belongs to (0 received … 5 publish).
  int? get failedStepHint {
    if (failedChecks.isEmpty) return null;
    for (final c in failedChecks) {
      final k = c.code;
      if (k == 'invalid_apk' || k == 'download_failed') return 1;
    }
    for (final c in failedChecks) {
      if (c.code.startsWith('virustotal')) return 3;
    }
    return 2;
  }
}

/// Thin REST client. It sends the SAME Firebase ID token the app already uses
/// for Supabase; the server validates it and decides what the user may see.
class SecurityApi {
  SecurityApi._();

  static bool get enabled => kSecurityApi.isNotEmpty;

  static Future<Map<String, dynamic>> _call(String method, String path,
      {Object? body, bool retried = false}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw const SecurityApiException(401, 'signin', 'Sign in to see the security status.');
    }
    final token = await user.getIdToken(retried); // true = force refresh
    final base = kSecurityApi.endsWith('/')
        ? kSecurityApi.substring(0, kSecurityApi.length - 1)
        : kSecurityApi;
    final req = http.Request(method, Uri.parse('$base$path'))
      ..headers.addAll({
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      });
    if (body != null) req.body = jsonEncode(body);
    final client = http.Client();
    try {
      final streamed = await client.send(req).timeout(const Duration(seconds: 20));
      final res = await http.Response.fromStream(streamed);
      if (res.statusCode == 401 && !retried) {
        return _call(method, path, body: body, retried: true); // refresh token once
      }
      dynamic json;
      try {
        json = jsonDecode(utf8.decode(res.bodyBytes));
      } catch (_) {}
      if (res.statusCode >= 200 && res.statusCode < 300) {
        return json is Map<String, dynamic> ? json : <String, dynamic>{};
      }
      final err = json is Map ? json['error'] : null;
      throw SecurityApiException(
        res.statusCode,
        err is Map ? _s(err['code']) : 'error',
        err is Map && _s(err['message']).isNotEmpty
            ? _s(err['message'])
            : 'The security service answered with an error (${res.statusCode}).',
      );
    } on TimeoutException {
      throw const SecurityApiException(0, 'timeout', 'The security service did not answer in time.');
    } on SocketException {
      throw const SecurityApiException(0, 'offline', 'Could not reach the security service. Check your connection.');
    } on http.ClientException {
      throw const SecurityApiException(0, 'offline', 'Could not reach the security service. Check your connection.');
    } finally {
      client.close();
    }
  }

  /// Starts the check (safe to call again: never creates a second run).
  static Future<SecurityStatus> process(String id) async =>
      SecurityStatus.fromJson(await _call('POST', '/api/v1/submissions/$id/process'));

  static Future<SecurityStatus> status(String id) async =>
      SecurityStatus.fromJson(await _call('GET', '/api/v1/submissions/$id/status'));

  static Future<SecurityReport> report(String id) async =>
      SecurityReport.fromJson(await _call('GET', '/api/v1/submissions/$id/report'));

  static Future<SecurityStatus> rescan(String id) async =>
      SecurityStatus.fromJson(await _call('POST', '/api/v1/submissions/$id/rescan'));
}
