/// Everything the backend's `details` block says about the developer's own APK.
/// Every field is optional: older backends send no `details`, and the app then falls
/// back to the short report.
library;

String _s(dynamic v) => v?.toString() ?? '';
int? _n(dynamic v) => v is num ? v.toInt() : (v == null ? null : int.tryParse('$v'));
bool? _b(dynamic v) => v is bool ? v : null;
DateTime? _t(dynamic v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();
List<String> _l(dynamic v) => v is List ? [for (final e in v) '$e'] : const <String>[];
Map<String, dynamic> _m(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : const {};
Iterable<Map<String, dynamic>> _maps(dynamic v) =>
    v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)) : const [];

class DetailCheck {
  final String code;
  final String message;
  final String severity;
  final bool passed;
  const DetailCheck(this.code, this.message, this.severity, this.passed);
}

class ComponentCount {
  final int total;
  final int exported;
  const ComponentCount(this.total, this.exported);
}

class AppFacts {
  final String label;
  final int? minSdk;
  final int? targetSdk;
  final int? apkSize;
  final bool? debuggable;
  final bool? testOnly;
  final bool? allowBackup;
  final bool? cleartextTraffic;
  final List<String> nativeAbis;
  final int? dexFiles;
  final Map<String, ComponentCount> components;
  const AppFacts({
    this.label = '',
    this.minSdk,
    this.targetSdk,
    this.apkSize,
    this.debuggable,
    this.testOnly,
    this.allowBackup,
    this.cleartextTraffic,
    this.nativeAbis = const [],
    this.dexFiles,
    this.components = const {},
  });

  factory AppFacts.fromJson(Map<String, dynamic> j) {
    ComponentCount comp(String k) {
      final c = _m(j[k]);
      return ComponentCount(_n(c['total']) ?? 0, _n(c['exported']) ?? 0);
    }

    return AppFacts(
      label: _s(j['label']),
      minSdk: _n(j['min_sdk']),
      targetSdk: _n(j['target_sdk']),
      apkSize: _n(j['apk_size']),
      debuggable: _b(j['debuggable']),
      testOnly: _b(j['test_only']),
      allowBackup: _b(j['allow_backup']),
      cleartextTraffic: _b(j['cleartext_traffic']),
      nativeAbis: _l(j['native_abis']),
      dexFiles: _n(j['dex_files']),
      components: {
        'Activities': comp('activities'),
        'Services': comp('services'),
        'Receivers': comp('receivers'),
        'Providers': comp('providers'),
      },
    );
  }
}

class PermissionFinding {
  final String permission;
  final String category;
  final String risk;
  final String explanation;
  const PermissionFinding(this.permission, this.category, this.risk, this.explanation);
}

class PermissionFacts {
  final List<String> all;
  final List<String> custom;
  final String riskLevel;
  final int? riskScore;
  final String summary;
  final List<PermissionFinding> findings;
  final List<String> combinations;
  const PermissionFacts({
    this.all = const [],
    this.custom = const [],
    this.riskLevel = '',
    this.riskScore,
    this.summary = '',
    this.findings = const [],
    this.combinations = const [],
  });

  factory PermissionFacts.fromJson(Map<String, dynamic> j) => PermissionFacts(
        all: _l(j['all']),
        custom: _l(j['custom']),
        riskLevel: _s(j['risk_level']),
        riskScore: _n(j['risk_score']),
        summary: _s(j['summary']),
        findings: [
          for (final f in _maps(j['findings']))
            PermissionFinding(_s(f['permission']), _s(f['category']), _s(f['risk']), _s(f['explanation']))
        ],
        // combinations can be strings or small objects; show either as text
        combinations: [
          if (j['combinations'] is List)
            for (final c in j['combinations'] as List)
              if (c is Map) (c['description'] ?? c['message'] ?? c['name'] ?? c.values.join(' · ')).toString() else '$c'
        ],
      );
}

class SignerFacts {
  final String sha256;
  final String subject;
  final String issuer;
  final DateTime? notBefore;
  final DateTime? notAfter;
  final String keyAlgorithm;
  final int? keyBits;
  final String signatureAlgorithm;
  const SignerFacts({
    this.sha256 = '',
    this.subject = '',
    this.issuer = '',
    this.notBefore,
    this.notAfter,
    this.keyAlgorithm = '',
    this.keyBits,
    this.signatureAlgorithm = '',
  });

  factory SignerFacts.fromJson(Map<String, dynamic> j) => SignerFacts(
        sha256: _s(j['sha256']),
        subject: _s(j['subject']),
        issuer: _s(j['issuer']),
        notBefore: _t(j['not_before']),
        notAfter: _t(j['not_after']),
        keyAlgorithm: _s(j['key_algorithm']),
        keyBits: _n(j['key_bits']),
        signatureAlgorithm: _s(j['signature_algorithm']),
      );
}

class Detection {
  final String engine;
  final String category;
  final String result;
  const Detection(this.engine, this.category, this.result);
}

class ScanFacts {
  final String status;
  final int malicious;
  final int suspicious;
  final int harmless;
  final int undetected;
  final int totalEngines;
  final DateTime? analysisDate;
  final String threatLabel;
  final List<String> threatNames;
  final String reportUrl;
  final List<Detection> detections;
  const ScanFacts({
    this.status = '',
    this.malicious = 0,
    this.suspicious = 0,
    this.harmless = 0,
    this.undetected = 0,
    this.totalEngines = 0,
    this.analysisDate,
    this.threatLabel = '',
    this.threatNames = const [],
    this.reportUrl = '',
    this.detections = const [],
  });

  factory ScanFacts.fromJson(Map<String, dynamic> j) => ScanFacts(
        status: _s(j['status']),
        malicious: _n(j['malicious']) ?? 0,
        suspicious: _n(j['suspicious']) ?? 0,
        harmless: _n(j['harmless']) ?? 0,
        undetected: _n(j['undetected']) ?? 0,
        totalEngines: _n(j['total_engines']) ?? 0,
        analysisDate: _t(j['analysis_date']),
        threatLabel: _s(j['threat_label']),
        threatNames: _l(j['threat_names']),
        reportUrl: _s(j['report_url']),
        detections: [
          for (final d in _maps(j['detections'])) Detection(_s(d['engine']), _s(d['category']), _s(d['result']))
        ],
      );
}

class TimelineEntry {
  final DateTime? at;
  final String type;
  final String label;
  const TimelineEntry(this.at, this.type, this.label);
}

class SecurityDetails {
  final List<DetailCheck> checks;
  final AppFacts? app;
  final PermissionFacts? permissions;
  final List<SignerFacts> signers;
  final List<String> signatureErrors;
  final List<String> signatureWarnings;
  final ScanFacts? scan;
  final List<TimelineEntry> timeline;
  const SecurityDetails({
    this.checks = const [],
    this.app,
    this.permissions,
    this.signers = const [],
    this.signatureErrors = const [],
    this.signatureWarnings = const [],
    this.scan,
    this.timeline = const [],
  });

  factory SecurityDetails.fromJson(Map<String, dynamic> j) {
    final notes = _m(j['signature_notes']);
    return SecurityDetails(
      checks: [
        for (final c in _maps(j['checks']))
          DetailCheck(_s(c['code']), _s(c['message']), _s(c['severity']), c['passed'] == true)
      ],
      app: j['app'] is Map ? AppFacts.fromJson(_m(j['app'])) : null,
      permissions: j['permissions'] is Map ? PermissionFacts.fromJson(_m(j['permissions'])) : null,
      signers: [for (final s in _maps(j['signers'])) SignerFacts.fromJson(s)],
      signatureErrors: _l(notes['errors']),
      signatureWarnings: _l(notes['warnings']),
      scan: j['scan'] is Map ? ScanFacts.fromJson(_m(j['scan'])) : null,
      timeline: [
        for (final e in _maps(j['timeline'])) TimelineEntry(_t(e['at']), _s(e['type']), _s(e['label']))
      ],
    );
  }
}
