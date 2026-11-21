/// Pure-Dart port of Orion's catalogue logic (CatalogProcessor.kt / Logic.kt):
/// release streams, versions, updates, categories, the storefront builder and
/// release-note cleaning. No Flutter or I/O here, so it is unit-testable.
library;

import 'dart:math' as math;

import 'orion_models.dart';

// ───────────────────────── versions ──────────────────────────────────────

String normalizeVersion(String? v) {
  var s = (v ?? '').toLowerCase().trim();
  if (s.startsWith('v')) s = s.substring(1);
  final dash = s.indexOf('-');
  if (dash >= 0) s = s.substring(0, dash);
  final plus = s.indexOf('+');
  if (plus >= 0) s = s.substring(0, plus);
  return s.replaceAll(RegExp(r'[^0-9.]'), '').trim();
}

bool isComparableVersion(String? v) => normalizeVersion(v).isNotEmpty;

int compareVersions(String? a, String? b) {
  if (a == null || a.isEmpty || b == null || b.isEmpty) return 0;
  final x = normalizeVersion(a), y = normalizeVersion(b);
  if (x.isEmpty || y.isEmpty || x == y) return 0;
  final p = x.split('.'), q = y.split('.');
  for (var i = 0; i < math.max(p.length, q.length); i++) {
    final m = i < p.length ? (int.tryParse(p[i]) ?? 0) : 0;
    final n = i < q.length ? (int.tryParse(q[i]) ?? 0) : 0;
    if (m != n) return m.compareTo(n);
  }
  return 0;
}

/// A build the store installed: [versionName] is what Android reports,
/// [offered] is the catalogue version that was installed.
class OrionInstalledBuild {
  final String versionName;
  final String offered;
  const OrionInstalledBuild(this.versionName, this.offered);
}

String preferredVersion(OrionApp app, [String stream = 'Stable']) {
  if (app.availableVersions.isEmpty) return app.latestVersion;
  for (final o in app.availableVersions) {
    if (o.type == stream) return o.version;
  }
  if (stream != 'Stable') {
    for (final o in app.availableVersions) {
      if (o.type == 'Stable') return o.version;
    }
  }
  return app.availableVersions.first.version;
}

/// The catalogue version the installed build stands for. A Beta or Nightly
/// often names itself differently from its release, so the build the store
/// installed is matched by its recorded offer first, then by an exact name.
OrionVersionOption? installedAs(
    OrionApp app, String installed, OrionInstalledBuild? build) {
  if (build != null && build.versionName == installed) {
    for (final o in app.availableVersions) {
      if (o.version == build.offered) return o;
    }
  }
  final raw = _stripV(installed.toLowerCase());
  for (final o in app.availableVersions) {
    if (_stripV(o.version.toLowerCase()) == raw) return o;
  }
  return null;
}

String _stripV(String s) => s.startsWith('v') ? s.substring(1) : s;

bool hasAvailableUpdate(OrionApp app, String? installed,
    {String stream = 'Stable', OrionInstalledBuild? build}) {
  if (installed == null || installed.isEmpty) return false;
  final offer = preferredVersion(app, stream);
  OrionVersionOption? known = installedAs(app, installed, build);
  if (known == null && build != null && build.versionName == installed) {
    known = OrionVersionOption(type: stream, version: build.offered);
  }
  if (known != null) {
    if (known.version == offer) return false;
    final c = compareVersions(offer, known.version);
    if (isComparableVersion(offer) &&
        isComparableVersion(known.version) &&
        normalizeVersion(offer) != normalizeVersion(known.version)) {
      return c > 0;
    }
    OrionVersionOption? offered;
    for (final o in app.availableVersions) {
      if (o.version == offer) {
        offered = o;
        break;
      }
    }
    return offered?.type == known.type;
  }
  return compareVersions(offer, installed) > 0;
}

// ───────────────────────── arch / size / stream ──────────────────────────

String determineArch(String name) {
  final n = name.toLowerCase();
  if (n.contains('arm64') || n.contains('v8a')) return 'ARM64';
  if (n.contains('armeabi') || n.contains('v7a')) return 'ARMv7';
  if (n.contains('x86_64') || n.contains('x64')) return 'x64';
  if (n.contains('x86')) return 'x86';
  return 'Universal';
}

const _versionNoise = [
  'armeabi-v7a', 'arm64-v8a', 'x86_64', 'x86', 'v7a', 'v8a', '-all', '_all',
  '-universal', '_universal', 'universal', '.apk', 'release', 'mod', 'beta',
  'alpha', 'nightly', 'debug',
];
final _versionRe = RegExp(r'v?(\d+(?:\.\d+)+)');

String? extractVersion(String? s) {
  if (s == null) return null;
  var c = s.toLowerCase().trim();
  for (final n in _versionNoise) {
    c = c.replaceAll(n, '');
  }
  return _versionRe.firstMatch(c)?.group(1)?.replaceAll('-', '.');
}

String formatSize(int? bytes) {
  if (bytes == null || bytes <= 0) return 'Varies';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  final i = (math.log(bytes) / math.log(1024)).floor().clamp(0, 4);
  final v = double.parse((bytes / math.pow(1024, i)).toStringAsFixed(1));
  final t = v % 1 == 0 ? v.toInt().toString() : v.toString();
  return '$t ${units[i]}';
}

double parseSizeMb(String? s) {
  final l = (s ?? '').toLowerCase();
  if (l.isEmpty || l.contains('varies')) return 0;
  final n = double.tryParse(l.replaceAll(RegExp(r'[^0-9.]'), ''));
  if (n == null) return 0;
  if (l.contains('gb')) return n * 1024;
  if (l.contains('kb')) return n / 1024;
  return n;
}

String detectStream(String file, String tag, bool prerelease) {
  final t = '$file $tag'.toLowerCase();
  bool any(List<String> k) => k.any(t.contains);
  if (any(['nightly', 'daily', 'snapshot'])) return 'Nightly';
  if (any(['alpha', 'canary', 'debug'])) return 'Alpha';
  if (any(['beta', 'preview', 'rc', 'pre']) || prerelease) return 'Beta';
  return 'Stable';
}

// ───────────────────────── catalogue parsing ─────────────────────────────

const _pcTags = {'windows', 'pc', 'desktop', 'win32', 'win64'};

String sanitizeUrl(Object? u) {
  final t = '${u ?? ''}'.trim();
  if (t.isEmpty || t.toLowerCase().startsWith('javascript:')) return '#';
  return t;
}

String _s(Map m, String k) {
  final v = m[k];
  if (v == null || v is Map || v is List) return '';
  return '$v'.trim();
}

List<String> _sl(Object? v) => [
      for (final e in (v as List? ?? const []))
        if (e != null && e is! Map && e is! List) '$e'.trim()
    ];

String _normalizePlatform(String p) => switch (p.toLowerCase().trim()) {
      'pc' || 'desktop' || 'windows' => 'PC',
      'tv' => 'TV',
      _ => 'Android',
    };

/// Port of `sanitizeApp`. Returns null for entries that are not objects.
OrionApp? sanitizeApp(Object? raw) {
  if (raw is! Map) return null;
  final tags = _sl(raw['tags']).where((t) => t.isNotEmpty).toList();
  var plat = _normalizePlatform(_s(raw, 'platform'));
  if (plat == 'Android' && tags.any((t) => _pcTags.contains(t.toLowerCase()))) {
    plat = 'PC';
  }
  var cat = _s(raw, 'category');
  if (cat.isEmpty) cat = 'Utility';
  cat = cat[0].toUpperCase() + cat.substring(1).toLowerCase();

  final pkg = _s(raw, 'packageName');
  final name = _s(raw, 'name').isEmpty ? 'Unknown App' : _s(raw, 'name');
  var id = _s(raw, 'id');
  if (id.isEmpty) id = pkg.isNotEmpty ? pkg : name;

  var icon = sanitizeUrl(raw['icon']);
  if (icon == '#') icon = '';

  final variants = <OrionVariant>[];
  final rv = raw['variants'];
  if (rv is List) {
    for (final v in rv) {
      if (v is! Map) continue;
      final u = _s(v, 'url');
      if (!u.startsWith('http')) continue;
      variants.add(OrionVariant(
          arch: _s(v, 'arch').isEmpty ? determineArch(u) : _s(v, 'arch'),
          url: u,
          size: (v['size'] as num?)?.toInt()));
    }
  }

  return OrionApp(
    id: id,
    name: name,
    description: _s(raw, 'description'),
    icon: icon,
    version: _s(raw, 'version').isEmpty ? 'Latest' : _s(raw, 'version'),
    latestVersion:
        _s(raw, 'latestVersion').isEmpty ? 'Latest' : _s(raw, 'latestVersion'),
    downloadUrl: sanitizeUrl(raw['downloadUrl']),
    variants: variants,
    repoUrl: _s(raw, 'repoUrl'),
    githubRepo: _s(raw, 'githubRepo'),
    gitlabRepo: _s(raw, 'gitlabRepo'),
    codebergRepo: _s(raw, 'codebergRepo'),
    gitlabDomain: _s(raw, 'gitlabDomain'),
    releaseKeyword: _s(raw, 'releaseKeyword'),
    packageName: pkg,
    category: cat,
    tags: tags,
    platform: plat,
    size: _s(raw, 'size'),
    author: _s(raw, 'author').isEmpty ? 'Unknown' : _s(raw, 'author'),
    screenshots: _sl(raw['screenshots'])
        .map(sanitizeUrl)
        .where((u) => u != '#')
        .toList(),
    officialSite: _s(raw, 'officialSite'),
    patches: _sl(raw['patches']),
  );
}

// ───────────────────────── mirror → versions ─────────────────────────────

class OrionMirrorAsset {
  final String name;
  final String url;
  final int? size;
  const OrionMirrorAsset(this.name, this.url, this.size);
}

class OrionMirrorRelease {
  final String tag;
  final String name;
  final bool prerelease;
  final String date;
  final List<OrionMirrorAsset> assets;
  const OrionMirrorRelease(
      this.tag, this.name, this.prerelease, this.date, this.assets);

  Map<String, dynamic> toMap() => {
        'tag': tag,
        'name': name,
        'pre': prerelease,
        'date': date,
        'assets': [
          for (final a in assets) [a.name, a.url, a.size]
        ],
      };

  factory OrionMirrorRelease.fromMap(Map m) => OrionMirrorRelease(
        '${m['tag'] ?? ''}',
        '${m['name'] ?? ''}',
        m['pre'] == true,
        '${m['date'] ?? ''}',
        [
          for (final a in (m['assets'] as List? ?? const []))
            if (a is List && a.length >= 3)
              OrionMirrorAsset('${a[0]}', '${a[1]}', (a[2] as num?)?.toInt())
        ],
      );

  /// One repo's releases from mirror.json, keeping only APK assets.
  static List<OrionMirrorRelease>? fromMirrorValue(Object? v) {
    final arr = v is List ? v : (v is Map ? [v] : null);
    if (arr == null) return null;
    final out = <OrionMirrorRelease>[];
    for (final r in arr) {
      if (r is! Map) continue;
      String s(String k) => r[k] == null ? '' : '${r[k]}';
      final assets = <OrionMirrorAsset>[];
      for (final a in (r['assets'] as List? ?? const [])) {
        if (a is! Map) continue;
        final n = a['name'] == null ? '' : '${a['name']}';
        final u = a['browser_download_url'] == null
            ? ''
            : '${a['browser_download_url']}';
        if (!n.toLowerCase().contains('apk') &&
            !u.toLowerCase().contains('.apk')) {
          continue;
        }
        assets.add(OrionMirrorAsset(n, u, (a['size'] as num?)?.toInt()));
      }
      if (assets.isEmpty) continue;
      final date = s('published_at').isEmpty ? s('created_at') : s('published_at');
      out.add(OrionMirrorRelease(
          s('tag_name'), s('name'), r['prerelease'] == true, date, assets));
    }
    return out;
  }
}

int _dateMillis(String d) {
  final full = DateTime.tryParse(d);
  if (full != null) return full.millisecondsSinceEpoch;
  if (d.length >= 10) {
    return DateTime.tryParse(d.substring(0, 10))?.millisecondsSinceEpoch ?? 0;
  }
  return 0;
}

const _archOrder = {'Universal': 1, 'ARM64': 2, 'ARMv7': 3};

/// Port of `processItem`: attach every release stream the mirror knows.
OrionApp processItem(OrionApp app, Map<String, List<OrionMirrorRelease>> mirror,
    {DateTime? now}) {
  List<OrionMirrorRelease>? releases;
  for (final k in app.mirrorKeyCandidates) {
    releases = mirror[k];
    if (releases != null) break;
  }
  if (releases == null) return app;

  final kw = app.releaseKeyword.isEmpty ? null : app.releaseKeyword.toLowerCase();
  final stamp = (now ?? DateTime.now()).toUtc().toIso8601String();
  final versions = <MapEntry<OrionVersionOption, int>>[];

  for (final r in releases) {
    final cands = r.assets.where((a) {
      final n = a.name.toLowerCase();
      return n.endsWith('.apk') ||
          a.url.toLowerCase().contains('.apk') ||
          n == 'apk' ||
          n.contains('apk');
    }).toList();
    List<OrionMirrorAsset> assets;
    if (kw == null) {
      assets = cands;
    } else {
      assets = cands
          .where((a) =>
              a.name.toLowerCase().contains(kw) ||
              a.url.toLowerCase().contains(kw))
          .toList();
      if (assets.isEmpty &&
          (r.name.toLowerCase().contains(kw) ||
              r.tag.toLowerCase().contains(kw))) {
        assets = cands;
      }
    }
    if (assets.isEmpty) continue;

    final stream = detectStream(assets.first.name, r.tag, r.prerelease);
    final tagLower = r.tag.toLowerCase();
    final tagV = (tagLower == 'latest' || tagLower == 'all')
        ? null
        : extractVersion(r.tag);
    final ver = extractVersion(assets.first.name) ??
        tagV ??
        extractVersion(r.name) ??
        (r.date.isEmpty ? stamp : r.date).split('T').first;

    final indexed = [
      for (var i = 0; i < assets.length; i++)
        (i, OrionVariant(
            arch: determineArch(assets[i].name),
            url: assets[i].url,
            size: assets[i].size))
    ]..sort((a, b) {
        final c = (_archOrder[a.$2.arch] ?? 4)
            .compareTo(_archOrder[b.$2.arch] ?? 4);
        return c != 0 ? c : a.$1.compareTo(b.$1); // stable
      });

    versions.add(MapEntry(
        OrionVersionOption(
          type: stream,
          version: ver,
          date: r.date.split('T').first,
          variants: [for (final e in indexed) e.$2],
          tag: r.tag,
        ),
        _dateMillis(r.date)));
  }
  if (versions.isEmpty) return app;

  final latest = <OrionVersionOption>[];
  for (final st in kOrionStreams) {
    MapEntry<OrionVersionOption, int>? best;
    for (final v in versions) {
      if (v.key.type != st) continue;
      if (best == null || v.value > best.value) best = v;
    }
    if (best != null) latest.add(best.key);
  }
  final def = latest.firstWhere((o) => o.type == 'Stable',
      orElse: () => latest.first);
  final v0 = def.variants.isEmpty ? null : def.variants.first;
  return app.copyWith(
    version: def.version,
    latestVersion: def.version,
    downloadUrl: (v0 != null && v0.url.isNotEmpty) ? v0.url : '#',
    variants: def.variants,
    availableVersions: latest,
    size: v0?.size != null ? formatSize(v0!.size) : app.size,
  );
}

/// A refresh whose mirror failed keeps each app's last known releases.
List<OrionApp> carryVersions(List<OrionApp> fresh, List<OrionApp> old) {
  final prev = {
    for (final a in old)
      if (a.availableVersions.isNotEmpty) a.id: a
  };
  if (prev.isEmpty) return fresh;
  return [
    for (final a in fresh)
      (a.availableVersions.isEmpty && prev[a.id] != null)
          ? a.copyWith(
              version: prev[a.id]!.version,
              latestVersion: prev[a.id]!.latestVersion,
              downloadUrl: prev[a.id]!.downloadUrl,
              variants: prev[a.id]!.variants,
              availableVersions: prev[a.id]!.availableVersions,
              size: prev[a.id]!.size)
          : a
  ];
}

final _ghRepoRe = RegExp(r'github\.com/([^/\s]+/[^/\s#?]+)', caseSensitive: false);

String? githubKey(OrionApp a) {
  String? k;
  if (a.githubRepo.trim().isNotEmpty) {
    k = a.githubRepo.replaceFirst('https://github.com/', '');
  } else if (a.repoUrl.isNotEmpty) {
    k = _ghRepoRe.firstMatch(a.repoUrl)?.group(1);
  }
  if (k == null) return null;
  k = k.trim();
  while (k!.endsWith('/')) {
    k = k.substring(0, k.length - 1);
  }
  if (k.endsWith('.git')) k = k.substring(0, k.length - 4);
  k = k.replaceAll(RegExp(r'^/+|/+$'), '').toLowerCase();
  return k.contains('/') ? k : null;
}

/// Stars from stars.json; when it could not be fetched each app keeps its count.
List<OrionApp> withStars(
    List<OrionApp> apps, Map<String, int>? stars, List<OrionApp> old) {
  final prev = stars == null
      ? {
          for (final a in old)
            if (a.stars != null) a.id: a.stars!
        }
      : <String, int>{};
  if ((stars == null || stars.isEmpty) && prev.isEmpty) return apps;
  return [
    for (final a in apps)
      stars != null
          ? (githubKey(a) != null && stars[githubKey(a)] != null
              ? a.copyWith(stars: stars[githubKey(a)])
              : a.copyWith(clearStars: true))
          : (prev[a.id] != null ? a.copyWith(stars: prev[a.id]) : a)
  ];
}

/// Mirror keys the catalogue needs; everything else in mirror.json is skipped.
Set<String> wantedMirrorKeys(Iterable<OrionApp> apps) =>
    {for (final a in apps) ...a.mirrorKeyCandidates};

// ───────────────────────── categories & search ───────────────────────────

final _nonAlnum = RegExp(r'[^a-z0-9\s]+');
final _spaces = RegExp(r'\s+');
String _norm(String v) =>
    v.toLowerCase().replaceAll(_nonAlnum, ' ').replaceAll(_spaces, ' ').trim();

class _Preset {
  final String id, label, icon, accent;
  final List<String> gradient;
  late final Set<String> names;
  late final Set<String> raw;
  late final List<String> keys;
  _Preset(this.id, this.label, this.icon, this.accent, this.gradient,
      List<String> raw0, List<String> keywords) {
    names = {_norm(label), _norm(id)};
    raw = raw0.map(_norm).toSet();
    keys = keywords.map(_norm).toList();
  }
}

final _presets = <_Preset>[
  _Preset('music', 'Music', 'fa-headphones', '#f472b6', ['#ec4899', '#8b5cf6'], [],
      ['music', 'song', 'songs', 'album', 'albums', 'listen', 'radio', 'deezer', 'scrobble']),
  _Preset('movies', 'Movies', 'fa-film', '#fb923c', ['#f97316', '#ef4444'], [],
      ['movie', 'movies', 'video', 'videos', 'watch', 'stream', 'streaming', 'netflix', 'prime video', 'hulu', 'youtube']),
  _Preset('anime', 'Anime', 'fa-dragon', '#a78bfa', ['#8b5cf6', '#ec4899'], [],
      ['anime', 'manga', 'anilist', 'komikku']),
  _Preset('health', 'Health', 'fa-heart-pulse', '#34d399', ['#10b981', '#14b8a6'], [],
      ['health', 'fitness', 'workout', 'habit', 'meditation', 'wellness']),
  _Preset('privacy', 'Privacy', 'fa-user-shield', '#2dd4bf', ['#14b8a6', '#06b6d4'], ['Privacy'],
      ['privacy', 'private', 'security', 'secure', 'encrypt', 'encrypted', 'authenticator', '2fa', 'totp', 'backup']),
  _Preset('social', 'Social', 'fa-comments', '#60a5fa', ['#3b82f6', '#6366f1'], ['Social'],
      ['social', 'community', 'chat', 'friends', 'messaging', 'anilist']),
  _Preset('developer', 'Developer', 'fa-code', '#f59e0b', ['#f59e0b', '#f97316'], ['Development'],
      ['developer', 'development', 'code', 'coding', 'ide', 'studio', 'terminal', 'debug']),
  _Preset('reading', 'Reading', 'fa-book-open', '#22c55e', ['#22c55e', '#84cc16'], [],
      ['reader', 'reading', 'book', 'books', 'comic', 'manga', 'novel']),
  _Preset('productivity', 'Productivity', 'fa-briefcase', '#06b6d4', ['#06b6d4', '#3b82f6'], [],
      ['productivity', 'workflow', 'organize', 'organise', 'notes', 'tasks', 'todo', 'calendar']),
  _Preset('utilities', 'Utilities', 'fa-toolbox', '#94a3b8', ['#475569', '#0f172a'], ['Utility', 'Utilities'],
      ['utility', 'tools', 'tool', 'wallpaper', 'download', 'manager', 'launcher', 'offline']),
];

class _Normed {
  final OrionApp src;
  final String cat;
  final List<String> tags;
  late final String hay;
  _Normed(this.src)
      : cat = _norm(src.category),
        tags = src.tags.map(_norm).toList() {
    hay =
        ' ${_norm([src.name, src.description, src.author, src.category, ...src.tags].join(' '))} ';
  }
}

final Map<String, _Normed> _normCache = {};
_Normed _normed(OrionApp a) {
  final c = _normCache[a.id];
  if (c != null && identical(c.src, a)) return c;
  // Bound the memo: each entry keeps a full copy of the description text.
  if (_normCache.length > 4000) _normCache.clear();
  return _normCache[a.id] = _Normed(a);
}

bool _matches(_Normed n, _Preset p) =>
    p.raw.contains(n.cat) ||
    n.tags.any(p.names.contains) ||
    p.keys.any((k) => n.hay.contains(' $k '));

_Preset? _findPreset(String label) {
  final l = _norm(label);
  for (final p in _presets) {
    if (p.names.contains(l)) return p;
  }
  return null;
}

bool Function(OrionApp) categoryFilter(String category) {
  if (category.isEmpty || category == 'All') return (_) => true;
  final c = _norm(category);
  final preset = _findPreset(category);
  return (a) {
    final n = _normed(a);
    return n.cat == c ||
        n.tags.contains(c) ||
        (preset != null && _matches(n, preset));
  };
}

int _cmp(String a, String b) => a.toLowerCase().compareTo(b.toLowerCase());

List<OrionCategoryCard> homepageCategoryCards(List<OrionApp> apps,
    {int limit = 10}) {
  final normed = apps.map(_normed).toList();
  final preset = [
    for (final p in _presets)
      OrionCategoryCard(
          id: p.id,
          label: p.label,
          icon: p.icon,
          count: normed.where((n) => _matches(n, p)).length,
          accent: p.accent,
          gradient: p.gradient)
  ].where((c) => c.count > 0).toList()
    ..sort((a, b) {
      final c = b.count.compareTo(a.count);
      return c != 0 ? c : _cmp(a.label, b.label);
    });
  final existing = preset.map((c) => _norm(c.label)).toSet();
  final counts = <String, int>{};
  for (final n in normed) {
    counts[n.cat] = (counts[n.cat] ?? 0) + 1;
  }
  final raw = apps
      .map((a) => a.category)
      .toSet()
      .map((c) => (c, counts[_norm(c)] ?? 0))
      .where((e) => e.$2 > 0 && !existing.contains(_norm(e.$1)))
      .toList()
    ..sort((a, b) {
      final c = b.$2.compareTo(a.$2);
      return c != 0 ? c : _cmp(a.$1, b.$1);
    });
  final rawCards = [
    for (final (c, n) in raw)
      OrionCategoryCard(
          id: 'raw-${_norm(c).replaceAll(_spaces, '-')}',
          label: c,
          icon: _norm(c).contains('social')
              ? 'fa-comments'
              : (_norm(c).contains('media') ? 'fa-photo-film' : 'fa-layer-group'),
          count: n,
          accent: '#64748b',
          gradient: const ['#334155', '#0f172a'])
  ];
  return [...preset, ...rawCards].take(limit).toList();
}

List<String> availableFilterCategories(List<OrionApp> apps) {
  final all = [
    'All',
    ...homepageCategoryCards(apps, limit: 12).map((c) => c.label),
    ...(apps.map((a) => a.category).toSet().toList()..sort(_cmp)),
  ];
  final seen = <String>{};
  return [
    for (final c in all)
      if (seen.add(_norm(c))) c
  ];
}

enum OrionSort { home, newest, oldest, nameAsc, nameDesc, sizeAsc, sizeDesc }

extension OrionSortX on OrionSort {
  String get label => switch (this) {
        OrionSort.home => 'Home page',
        OrionSort.newest => 'Recently added',
        OrionSort.oldest => 'Oldest added',
        OrionSort.nameAsc => 'Name (A-Z)',
        OrionSort.nameDesc => 'Name (Z-A)',
        OrionSort.sizeAsc => 'Size (smallest)',
        OrionSort.sizeDesc => 'Size (largest)',
      };
}

List<OrionApp> searchApps(
    String q, String category, OrionSort sort, List<OrionApp> apps) {
  final t = q.trim().toLowerCase();
  var out = apps;
  if (t.isNotEmpty) {
    final scored = <(OrionApp, int)>[];
    for (final a in apps) {
      final n = a.name.toLowerCase();
      final s = (n.contains(t) ? 10 : 0) +
          (n.startsWith(t) ? 5 : 0) +
          (a.author.toLowerCase().contains(t) ? 5 : 0) +
          (a.description.toLowerCase().contains(t) ? 1 : 0) +
          (a.id.toLowerCase().contains(t) ? 2 : 0);
      if (s > 0) scored.add((a, s));
    }
    scored.sort((a, b) => b.$2.compareTo(a.$2));
    out = [for (final e in scored) e.$1];
  }
  if (category != 'All') out = out.where(categoryFilter(category)).toList();
  switch (sort) {
    case OrionSort.nameAsc:
      return [...out]..sort((a, b) => _cmp(a.name, b.name));
    case OrionSort.nameDesc:
      return [...out]..sort((a, b) => _cmp(b.name, a.name));
    case OrionSort.sizeAsc:
      return [...out]
        ..sort((a, b) => parseSizeMb(a.size).compareTo(parseSizeMb(b.size)));
    case OrionSort.sizeDesc:
      return [...out]
        ..sort((a, b) => parseSizeMb(b.size).compareTo(parseSizeMb(a.size)));
    case OrionSort.newest:
      return t.isEmpty ? out.reversed.toList() : out;
    default:
      return out;
  }
}

// ───────────────────────── storefront ────────────────────────────────────

final _orionWord = RegExp(r'\bOrion(\s+Store)?\b', caseSensitive: false);

/// Titles and notes that come from Orion's remote config are shown under
/// this store's own name.
String brandText(String s) => s.replaceAll(_orionWord, 'Dark Store');
String? brandTextN(String? s) => s == null ? null : brandText(s);


int dailySeed([DateTime? d]) {
  final n = d ?? DateTime.now();
  return n.year * 10000 + n.month * 100 + n.day;
}

int _i32(int x) {
  x &= 0xFFFFFFFF;
  return x >= 0x80000000 ? x - 0x100000000 : x;
}

int _ushr(int x, int n) => (x & 0xFFFFFFFF) >> n;
int _imul(int a, int b) => _i32((a & 0xFFFFFFFF) * (b & 0xFFFFFFFF));

/// Orion's seeded shuffle (mulberry32), so "Featured Today" is stable per day.
List<T> seededShuffle<T>(List<T> list, int seed) {
  var a = seed;
  double rng() {
    a = _i32(a + 0x6D2B79F5);
    var t = a;
    t = _imul(t ^ _ushr(t, 15), t | 1);
    t = _i32(t ^ _i32(t + _imul(t ^ _ushr(t, 7), t | 61)));
    return ((t ^ _ushr(t, 14)) & 0xFFFFFFFF) / 4294967296.0;
  }

  final r = [...list];
  for (var i = r.length - 1; i >= 1; i--) {
    final j = (rng() * (i + 1)).floor();
    final tmp = r[i];
    r[i] = r[j];
    r[j] = tmp;
  }
  return r;
}

String monogram(String title) {
  final w = title
      .split(RegExp(r'\s+'))
      .map((e) => e.replaceAll(RegExp(r'[^A-Za-z0-9]'), ''))
      .where((e) => e.isNotEmpty)
      .toList();
  if (w.isEmpty) return 'B';
  if (w.length == 1) return w[0][0].toUpperCase();
  return (w[0][0] + w[1][0]).toUpperCase();
}

String _anim(String? a) =>
    const {'snowfall', 'confetti', 'spark', 'none'}.contains(a) ? a! : 'snowfall';

List<OrionApp> _resolve(List<String>? ids, Map<String, OrionApp> map) => [
      for (final id in (ids ?? const <String>[]).toSet())
        if (map[id] != null) map[id]!
    ];

List<OrionModule> _defaultModules(List<OrionApp> apps, int seed) {
  final s = seededShuffle(apps, seed + 17).map((a) => a.id).toList();
  List<String> sl(int a, int b) =>
      s.sublist(math.min(a, s.length), math.min(b, s.length));
  return [
    const OrionModule(
        id: 'default_category_cards',
        type: 'category_cards',
        title: 'Browse by Category',
        subtitle: 'Swipe the cards, then tap one to show only matching apps',
        insertAfterCategory: 0,
        animation: 'confetti'),
    OrionModule(
        id: 'default_curved_showcase',
        type: 'curved_apps',
        title: 'Curated Spotlight',
        subtitle: 'A quick 6-app mix you should not miss',
        insertAfterCategory: 2,
        animation: 'snowfall',
        appIds: s.take(6).toList()),
    OrionModule(
        id: 'default_recommended_bundles',
        type: 'recommendation_bundles',
        title: 'Recommended App Bundles',
        subtitle: 'Install in packs for faster setup',
        insertAfterCategory: 4,
        animation: 'spark',
        bundles: [
          OrionBundleConfig(
              id: 'default_bundle_daily',
              title: 'Daily Driver Kit',
              description: 'Core apps for your everyday workflow',
              appIds: sl(0, 3),
              badge: 'Starter',
              icon: 'fa-bolt'),
          OrionBundleConfig(
              id: 'default_bundle_media',
              title: 'Media Escape',
              description: 'Watch, listen, and unwind quickly',
              appIds: sl(3, 6),
              badge: 'Popular',
              icon: 'fa-photo-film'),
          OrionBundleConfig(
              id: 'default_bundle_power',
              title: 'Power User Stack',
              description: 'Advanced tools for people who build and tweak',
              appIds: sl(6, 9),
              badge: 'Pro',
              icon: 'fa-terminal'),
        ]),
  ];
}

(int, OrionCollection)? _interlude(OrionModule m, int index,
    List<OrionApp> apps, Map<String, OrionApp> map, int seed) {
  final ins = math.max(0, (m.insertAfterCategory ?? (2.0 + index * 2)).floor());
  final an = _anim(m.animation);
  switch (m.type) {
    case 'category_cards':
      final src = _resolve(m.appIds, map);
      final cards = homepageCategoryCards(src.isEmpty ? apps : src);
      if (cards.isEmpty) return null;
      return (
        ins,
        OrionCollection(
            id: m.id,
            title: brandText(m.title),
            type: OrionCollectionType.categoryCards,
            subtitle: brandTextN(m.subtitle),
            animation: an,
            categoryCards: cards)
      );
    case 'curved_apps':
      final sel = _resolve(m.appIds, map);
      final taken = sel.map((a) => a.id).toSet();
      for (final a in seededShuffle(apps, seed + index + 41)) {
        if (sel.length >= 6) break;
        if (taken.add(a.id)) sel.add(a);
      }
      if (sel.isEmpty) return null;
      return (
        ins,
        OrionCollection(
            id: m.id,
            title: brandText(m.title),
            type: OrionCollectionType.bundle,
            subtitle: brandTextN(m.subtitle),
            animation: an,
            apps: sel.take(6).toList())
      );
    case 'recommendation_bundles':
      var b = <OrionBundle>[];
      final cfg = m.bundles ?? const <OrionBundleConfig>[];
      for (var i = 0; i < cfg.length; i++) {
        final c = cfg[i];
        final ap = _resolve(c.appIds, map);
        if (ap.isEmpty) continue;
        final title = c.title.isEmpty ? 'Bundle ${i + 1}' : brandText(c.title);
        b.add(OrionBundle(
            id: c.id.isEmpty ? '${m.id}-bundle-$i' : c.id,
            title: title,
            description: (c.description?.isNotEmpty ?? false)
                ? brandText(c.description!)
                : 'Recommended apps',
            appIds: c.appIds,
            apps: ap,
            color: c.color,
            badge: c.badge,
            icon: c.icon,
            monogram: (c.monogram?.isNotEmpty ?? false)
                ? c.monogram!
                : monogram(title)));
      }
      if (b.isEmpty) {
        final r = _resolve(m.appIds, map);
        final src = r.isEmpty ? seededShuffle(apps, seed + index + 67).take(9).toList() : r;
        const badges = ['Hot', 'Fresh', 'Classic'];
        const icons = ['fa-wand-magic-sparkles', 'fa-headphones', 'fa-rocket'];
        for (var i = 0; i < 3; i++) {
          final ch = src.skip(i * 3).take(3).toList();
          if (ch.length < 2) continue;
          b.add(OrionBundle(
              id: '${m.id}-bundle-$i',
              title: 'Recommended Pack ${i + 1}',
              description: 'Hand-picked apps that work great together',
              appIds: ch.map((a) => a.id).toList(),
              apps: ch,
              badge: badges[i],
              icon: icons[i],
              monogram: monogram('Recommended Pack ${i + 1}')));
        }
      }
      if (b.isEmpty) return null;
      return (
        ins,
        OrionCollection(
            id: m.id,
            title: brandText(m.title),
            type: OrionCollectionType.recommendationBundles,
            subtitle: brandTextN(m.subtitle),
            animation: an,
            bundles: b)
      );
  }
  return null;
}

bool _forPlatform(OrionModule m, String p) {
  final v = (m.platform ?? 'all').toLowerCase();
  return v == 'all' || v == p.toLowerCase();
}

/// Port of `storefront()`: Featured Today, Recommended, New & Updated, one
/// row per category, the config-driven interludes (categories, spotlight,
/// bundles), Most popular / Hidden gems, and two curated tag rows.
List<OrionCollection> buildStorefront(List<OrionApp> all,
    {String platform = 'Android',
    List<OrionModule> modules = const [],
    int? seed}) {
  final sd = seed ?? dailySeed();
  final apps = all.where((a) => a.platform.toLowerCase() == platform.toLowerCase()).toList();
  if (apps.isEmpty) return const [];
  final map = {for (final a in apps) a.id: a};
  final byCat = <String, List<OrionApp>>{};
  final byTag = <String, List<OrionApp>>{};
  for (final a in apps) {
    if (a.category != 'All') (byCat[a.category] ??= []).add(a);
    for (final t in a.tags) {
      (byTag[t] ??= []).add(a);
    }
  }
  final out = <OrionCollection>[
    OrionCollection(
        id: 'hero_daily',
        title: 'Featured Today',
        type: OrionCollectionType.hero,
        apps: seededShuffle(apps, sd).take(5).toList()),
    OrionCollection(
        id: 'recommended_daily',
        title: 'Recommended For You',
        type: OrionCollectionType.swimlane,
        apps: seededShuffle(apps, sd + 1).take(10).toList()),
    OrionCollection(
        id: 'new_updated',
        title: 'New & Updated',
        type: OrionCollectionType.swimlane,
        apps: apps.reversed.take(12).toList(),
        totalAppCount: math.min(apps.length, 18)),
  ];
  final rows = [
    for (final e in byCat.entries)
      if (e.value.length >= 3)
        OrionCollection(
            id: 'cat_${e.key.toLowerCase()}',
            title: 'Top in ${e.key}',
            type: OrionCollectionType.swimlane,
            filter: e.key,
            apps: e.value.take(12).toList())
  ];
  var active = modules
      .where((m) => _forPlatform(m, platform) && m.type != 'update_pills')
      .toList();
  if (active.isEmpty) active = _defaultModules(apps, sd);
  if (active.every((m) => m.type != 'category_cards')) {
    active = [
      OrionModule(
          id: 'default_category_cards_${platform.toLowerCase()}',
          type: 'category_cards',
          title: 'Browse by Category',
          subtitle: 'Swipe the cards, then tap one to show only matching apps',
          insertAfterCategory: 0,
          animation: 'confetti'),
      ...active
    ];
  }
  final inter = <(int, OrionCollection)>[];
  var idx = 0;
  for (final m in active.where((m) => _forPlatform(m, platform))) {
    final r = _interlude(m, idx++, apps, map, sd);
    if (r != null) inter.add(r);
  }
  // stable sort by insertion point
  final order = [for (var i = 0; i < inter.length; i++) (i, inter[i])]
    ..sort((a, b) {
      final c = a.$2.$1.compareTo(b.$2.$1);
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
  final sorted = [for (final e in order) e.$2];
  var ii = 0;
  while (ii < sorted.length && sorted[ii].$1 <= 0) {
    out.add(sorted[ii++].$2);
  }
  for (var n = 0; n < rows.length; n++) {
    out.add(rows[n]);
    while (ii < sorted.length && n + 1 >= sorted[ii].$1) {
      out.add(sorted[ii++].$2);
    }
  }
  while (ii < sorted.length) {
    out.add(sorted[ii++].$2);
  }

  // Most popular / Hidden gems, three category rows after the bundles.
  final starred = apps.where((a) => (a.stars ?? 0) > 0).toList()
    ..sort((a, b) => (b.stars ?? 0).compareTo(a.stars ?? 0));
  if (starred.length >= 12) {
    final b = out.indexWhere(
        (c) => c.type == OrionCollectionType.recommendationBundles);
    var at = b < 0 ? out.length : b + 1;
    var cats = 0;
    while (at < out.length && cats < 3) {
      if (out[at].id.startsWith('cat_')) cats++;
      at++;
    }
    final top = starred.take(12).toList();
    final topIds = top.map((a) => a.id).toSet();
    final gems = starred.reversed.where((a) => !topIds.contains(a.id)).take(12).toList();
    out.insertAll(at, [
      OrionCollection(
          id: 'most_popular',
          title: 'Most popular',
          type: OrionCollectionType.ranked,
          subtitle: 'The most starred on GitHub',
          apps: top),
      if (gems.length >= 6)
        OrionCollection(
            id: 'hidden_gems',
            title: 'Hidden gems',
            type: OrionCollectionType.ranked,
            subtitle: 'Fewest stars, worth a look',
            apps: gems),
    ]);
  }
  for (final t in seededShuffle(byTag.keys.toList(), sd + 2).take(2)) {
    final l = byTag[t]!;
    if (l.length >= 3) {
      out.add(OrionCollection(
          id: 'tag_${t.toLowerCase()}',
          title: 'Curated: $t',
          type: OrionCollectionType.swimlane,
          filter: t,
          apps: l.take(12).toList()));
    }
  }
  return out;
}

// ───────────────────────── release notes ─────────────────────────────────

final _dropHeading = RegExp(
    r'^[#*_\s]*(full changelog|new contributors|assets|checksums?|sha-?256|md5|download|installation)\b.*$',
    caseSensitive: false);

/// Release notes as plain readable lines (port of Orion's `cleanNotes`).
String cleanNotes(String md) {
  var t = md.replaceAll('\r', '');
  t = t.replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '');
  t = t.replaceAll(RegExp(r'```.*?```', dotAll: true), '');
  t = t.replaceAll(
      RegExp(r'<details>.*?</details>', dotAll: true, caseSensitive: false), '');
  t = t.replaceAll(RegExp(r'!\[[^\]]*\]\([^)]*\)'), '');
  t = t.replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]*\)'), (m) => m.group(1)!);
  t = t.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');
  t = t.replaceAll(RegExp(r'<[^>]+>'), '');

  final kept = <String>[];
  var skip = false;
  for (final raw in t.split('\n')) {
    final l = raw.trim();
    final h = l.startsWith('#');
    final dropped = _dropHeading.hasMatch(l);
    final off = h ? dropped : skip;
    if (!off && !(dropped && !h)) kept.add(l);
    skip = off;
  }
  final cleaned = <String>[];
  for (final l0 in kept) {
    if (l0.startsWith('|')) continue;
    if (RegExp(r'^[-*_=]{3,}$').hasMatch(l0)) continue;
    if (RegExp(r'\b[0-9a-fA-F]{32,}\b').hasMatch(l0)) continue;
    var l = l0
        .replaceAll(RegExp(r'\s+by @[\w-]+( in \S+)?'), '')
        .replaceAll(RegExp(r'https?://\S+'), '')
        .replaceAll(RegExp(r'(?<!\w):[a-z0-9_+-]+:(?!\w)'), '')
        .replaceAll(RegExp(r'(\*\*|__|~~|`)'), '')
        .replaceAllMapped(
            RegExp(r'(?<![\w*])\*(?!\s)([^*]+)\*'), (m) => m.group(1)!)
        .replaceAll(RegExp(r'\(\s*\)'), '');
    l = l.replaceAll(RegExp(r'[ :,]+$'), '');
    final b = RegExp(r'^[-*+]\s+(\[[ xX]\]\s+)?').firstMatch(l);
    if (b != null) l = '• ${l.substring(b.end).trim()}';
    cleaned.add(l);
  }
  final fin = cleaned.where((l) {
    if (l == '•') return false;
    if (l.startsWith('•') && l.substring(1).trim().isEmpty && l.isNotEmpty) return false;
    if (l.startsWith('#')) {
      final h = l.replaceFirst(RegExp(r'^#+'), '').trim();
      if (h.isEmpty ||
          RegExp(r'^(what.?s changed|changelog|changes)$').hasMatch(h.toLowerCase())) {
        return false;
      }
    }
    return true;
  }).toList();
  final joined = fin.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  return joined.split('\n').take(40).join('\n');
}

/// API URL for one release of [app] and the JSON field holding its notes.
(String, String)? releaseNotesApi(OrionApp app, String tag) {
  if (tag.trim().isEmpty || app.forge == OrionForge.none) return null;
  final t = Uri.encodeComponent(tag);
  switch (app.forge) {
    case OrionForge.github:
      return ('https://api.github.com/repos/${app.repo}/releases/tags/$t', 'body');
    case OrionForge.gitlab:
      return (
        'https://${app.host}/api/v4/projects/${Uri.encodeComponent(app.repo)}/releases/$t',
        'description'
      );
    case OrionForge.codeberg:
      return (
        'https://${app.host}/api/v1/repos/${app.repo}/releases/tags/$t',
        'body'
      );
    case OrionForge.none:
      return null;
  }
}

// ───────────────────────── images ────────────────────────────────────────

final _playSize = RegExp(r'=[swh]\d+');
final _playSizeTail = RegExp(r'=[swh]\d+[^/]*$');

/// Orion's image optimiser: Play images resize on Google's CDN, everything
/// else goes through wsrv.nl as small WebP (a big saving on slow mobile data).
String optimizedImageUrl(String? url, {int? width, int? height}) {
  if (url == null || url.isEmpty) return '';
  if (url.startsWith('data:') ||
      url.startsWith('blob:') ||
      url.startsWith('file:') ||
      url.startsWith('/')) {
    return url;
  }
  if (url.contains('googleusercontent.com') || url.contains('ggpht.com')) {
    final base = _playSize.hasMatch(url) ? url.replaceFirst(_playSizeTail, '') : url;
    final dims = [if (width != null) 'w$width', if (height != null) 'h$height'];
    return '$base=${(dims.isEmpty ? ['w2560', 'h1440'] : dims).join('-')}-rw';
  }
  final q = (width != null && width <= 112)
      ? 60
      : (width != null && width < 200 ? 68 : 95);
  final b = StringBuffer(
      'https://wsrv.nl/?url=${Uri.encodeComponent(url)}&output=webp&q=$q&l=1&il=${(width != null && width < 200) ? 0 : 1}&maxage=31d&n=-1');
  if (width != null) b.write('&w=$width');
  if (height != null) b.write('&h=$height');
  return b.toString();
}

/// Every host serving a raw GitHub file: GitHub, then raw.githack and
/// jsDelivr for networks that block raw.githubusercontent.com.
List<String> rawMirrors(String url) {
  final m = RegExp(
          r'^https://raw\.githubusercontent\.com/([^/]+)/([^/]+)/(?:refs/heads/)?([^/]+)/(.+)$')
      .firstMatch(url.trim());
  if (m == null) return [url];
  final o = m.group(1), r = m.group(2), b = m.group(3), p = m.group(4);
  return [
    url,
    'https://raw.githack.com/$o/$r/$b/$p',
    'https://cdn.jsdelivr.net/gh/$o/$r@$b/$p',
  ];
}
