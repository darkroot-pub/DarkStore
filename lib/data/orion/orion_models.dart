/// Data model of the Orion Store catalogue (github.com/RookieEnough/Orion-Data).
/// Mirrors Orion's own `AppItem` / `VersionOption` / `AppVariant` so the
/// catalogue, the release mirror and the install logic behave the same way.
library;

enum OrionForge { github, gitlab, codeberg, none }

extension OrionForgeX on OrionForge {
  String get label => switch (this) {
        OrionForge.github => 'GitHub',
        OrionForge.gitlab => 'GitLab',
        OrionForge.codeberg => 'Codeberg',
        OrionForge.none => 'Direct',
      };
}

OrionForge _forgeFromName(String s) => OrionForge.values
    .firstWhere((f) => f.name == s, orElse: () => OrionForge.none);

class OrionException implements Exception {
  final String message;
  const OrionException(this.message);
  @override
  String toString() => message;
}

/// Release streams, in Orion's order.
const kOrionStreams = ['Stable', 'Beta', 'Alpha', 'Nightly'];

/// One downloadable build. [arch] uses Orion's labels:
/// ARM64, ARMv7, x64, x86, Universal.
class OrionVariant {
  final String arch;
  final String url;
  final int? size;
  const OrionVariant({required this.arch, required this.url, this.size});

  Map<String, dynamic> toMap() => {'arch': arch, 'url': url, 'size': size};

  factory OrionVariant.fromMap(Map m) => OrionVariant(
        arch: '${m['arch'] ?? ''}',
        url: '${m['url'] ?? ''}',
        size: (m['size'] as num?)?.toInt(),
      );
}

/// The newest release of one stream (Stable / Beta / Alpha / Nightly).
class OrionVersionOption {
  final String type;
  final String version;
  final String date; // yyyy-MM-dd
  final List<OrionVariant> variants;
  final String tag; // release tag, used to fetch release notes

  const OrionVersionOption({
    this.type = 'Stable',
    this.version = '',
    this.date = '',
    this.variants = const [],
    this.tag = '',
  });

  Map<String, dynamic> toMap() => {
        'type': type,
        'version': version,
        'date': date,
        'tag': tag,
        'variants': variants.map((v) => v.toMap()).toList(),
      };

  factory OrionVersionOption.fromMap(Map m) => OrionVersionOption(
        type: '${m['type'] ?? 'Stable'}',
        version: '${m['version'] ?? ''}',
        date: '${m['date'] ?? ''}',
        tag: '${m['tag'] ?? ''}',
        variants: [
          for (final v in (m['variants'] as List? ?? const []))
            if (v is Map) OrionVariant.fromMap(v)
        ],
      );
}

class OrionApp {
  final String id; // raw catalogue id, no prefix
  final String name;
  final String description;
  final String icon;
  final String version;
  final String latestVersion;
  final String downloadUrl; // '#' when none
  final List<OrionVariant> variants;
  final List<OrionVersionOption> availableVersions;
  final String repoUrl;
  final String githubRepo;
  final String gitlabRepo;
  final String codebergRepo;
  final String gitlabDomain;
  final String releaseKeyword;
  final String packageName;
  final String category;
  final List<String> tags;
  final String platform;
  final String size;
  final String author;
  final List<String> screenshots;
  final String officialSite;
  final List<String> patches;
  final int? stars;

  OrionApp({
    required this.id,
    this.name = 'Unknown App',
    this.description = '',
    this.icon = '',
    this.version = 'Latest',
    this.latestVersion = 'Latest',
    this.downloadUrl = '#',
    this.variants = const [],
    this.availableVersions = const [],
    this.repoUrl = '',
    this.githubRepo = '',
    this.gitlabRepo = '',
    this.codebergRepo = '',
    this.gitlabDomain = '',
    this.releaseKeyword = '',
    this.packageName = '',
    this.category = 'Utility',
    this.tags = const [],
    this.platform = 'Android',
    this.size = '',
    this.author = 'Unknown',
    this.screenshots = const [],
    this.officialSite = '',
    this.patches = const [],
    this.stars,
  });

  String get appId => 'orion_$id';

  OrionApp copyWith({
    String? version,
    String? latestVersion,
    String? downloadUrl,
    List<OrionVariant>? variants,
    List<OrionVersionOption>? availableVersions,
    String? size,
    int? stars,
    bool clearStars = false,
    String? category,
    String? platform,
    String? icon,
    List<String>? screenshots,
    String? id,
  }) =>
      OrionApp(
        id: id ?? this.id,
        name: name,
        description: description,
        icon: icon ?? this.icon,
        version: version ?? this.version,
        latestVersion: latestVersion ?? this.latestVersion,
        downloadUrl: downloadUrl ?? this.downloadUrl,
        variants: variants ?? this.variants,
        availableVersions: availableVersions ?? this.availableVersions,
        repoUrl: repoUrl,
        githubRepo: githubRepo,
        gitlabRepo: gitlabRepo,
        codebergRepo: codebergRepo,
        gitlabDomain: gitlabDomain,
        releaseKeyword: releaseKeyword,
        packageName: packageName,
        category: category ?? this.category,
        tags: tags,
        platform: platform ?? this.platform,
        size: size ?? this.size,
        author: author,
        screenshots: screenshots ?? this.screenshots,
        officialSite: officialSite,
        patches: patches,
        stars: clearStars ? null : (stars ?? this.stars),
      );

  // ---- where the releases live (same rules as Orion's mirror generator) ----

  late final _SourceInfo _src = _deriveSource();

  OrionForge get forge => _src.forge;

  /// "owner/repo" (GitLab: "group/sub/project").
  String get repo => _src.repo;

  /// API host: github.com / gitlab.com / codeberg.org / self-hosted GitLab.
  String get host => _src.host;

  String get keyword => releaseKeyword;

  /// Key of this app's repo inside mirror.json: `github::github.com::owner/repo`.
  String? get mirrorKey => _src.forge == OrionForge.none
      ? null
      : '${_src.forge.name}::${_src.host}::${_src.repo}'.toLowerCase();

  /// Every key mirror.json might file this app's releases under (Orion's
  /// own lookup order first).
  List<String> get mirrorKeyCandidates {
    final out = <String>[];
    String lc(String s) => s.trim().toLowerCase();
    String cleanRepoPath(String s) {
      var r = s.trim();
      r = r.replaceFirst(
          RegExp(r'^https?://(www\.)?(github\.com|gitlab\.com|codeberg\.org)/'),
          '');
      while (r.endsWith('/')) {
        r = r.substring(0, r.length - 1);
      }
      if (r.endsWith('.git')) r = r.substring(0, r.length - 4);
      while (r.endsWith('/')) {
        r = r.substring(0, r.length - 1);
      }
      return lc(r);
    }

    if (githubRepo.isNotEmpty) {
      out.add(lc('github::github.com::$githubRepo'));
    } else if (gitlabRepo.isNotEmpty) {
      out.add(lc(
          'gitlab::${gitlabDomain.isEmpty ? 'gitlab.com' : gitlabDomain}::$gitlabRepo'));
    } else if (codebergRepo.isNotEmpty) {
      out.add(lc('codeberg::codeberg.org::$codebergRepo'));
    }
    final mk = mirrorKey;
    if (mk != null) out.add(mk);
    if (repoUrl.isNotEmpty) out.add(cleanRepoPath(repoUrl));
    if (githubRepo.isNotEmpty) out.add(lc(githubRepo));
    if (gitlabRepo.isNotEmpty) out.add(lc(gitlabRepo));
    if (codebergRepo.isNotEmpty) out.add(lc(codebergRepo));
    return out.toSet().toList();
  }

  /// True when there is something the store can download in-app.
  bool get canInstallInApp =>
      (downloadUrl.isNotEmpty && downloadUrl != '#') ||
      variants.isNotEmpty ||
      availableVersions.isNotEmpty ||
      forge != OrionForge.none;

  /// Newest option of [stream]; falls back to Stable, then anything.
  OrionVersionOption? optionFor(String stream) {
    if (availableVersions.isEmpty) return null;
    for (final o in availableVersions) {
      if (o.type == stream) return o;
    }
    if (stream != 'Stable') {
      for (final o in availableVersions) {
        if (o.type == 'Stable') return o;
      }
    }
    return availableVersions.first;
  }

  static String _cleanRepo(String raw) {
    var r = raw.trim();
    final u = Uri.tryParse(r);
    if (u != null && u.hasScheme && u.host.isNotEmpty) r = u.path;
    r = r.replaceAll(RegExp(r'^/+|/+$'), '');
    final dash = r.indexOf('/-/');
    if (dash > 0) r = r.substring(0, dash);
    if (r.endsWith('.git')) r = r.substring(0, r.length - 4);
    return r;
  }

  _SourceInfo _deriveSource() {
    if (githubRepo.isNotEmpty) {
      return _SourceInfo(OrionForge.github, _cleanRepo(githubRepo), 'github.com');
    }
    if (gitlabRepo.isNotEmpty) {
      return _SourceInfo(OrionForge.gitlab, _cleanRepo(gitlabRepo),
          gitlabDomain.isEmpty ? 'gitlab.com' : gitlabDomain);
    }
    if (codebergRepo.isNotEmpty) {
      return _SourceInfo(
          OrionForge.codeberg, _cleanRepo(codebergRepo), 'codeberg.org');
    }
    if (repoUrl.isNotEmpty) {
      final u = Uri.tryParse(repoUrl);
      final h = (u?.host ?? '').toLowerCase().replaceFirst('www.', '');
      OrionForge f = OrionForge.none;
      if (h == 'github.com') {
        f = OrionForge.github;
      } else if (h == 'codeberg.org') {
        f = OrionForge.codeberg;
      } else if (h.contains('gitlab')) {
        f = OrionForge.gitlab;
      }
      if (f != OrionForge.none) {
        var r = _cleanRepo(repoUrl);
        if (f != OrionForge.gitlab) {
          // owner/repo only
          final p = r.split('/');
          r = p.length >= 2 ? '${p[0]}/${p[1]}' : '';
        }
        if (r.contains('/')) return _SourceInfo(f, r, h);
      }
    }
    return const _SourceInfo(OrionForge.none, '', '');
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'description': description,
        'icon': icon,
        'version': version,
        'latestVersion': latestVersion,
        'downloadUrl': downloadUrl,
        'variants': variants.map((v) => v.toMap()).toList(),
        'availableVersions': availableVersions.map((v) => v.toMap()).toList(),
        'repoUrl': repoUrl,
        'githubRepo': githubRepo,
        'gitlabRepo': gitlabRepo,
        'codebergRepo': codebergRepo,
        'gitlabDomain': gitlabDomain,
        'releaseKeyword': releaseKeyword,
        'packageName': packageName,
        'category': category,
        'tags': tags,
        'platform': platform,
        'size': size,
        'author': author,
        'screenshots': screenshots,
        'officialSite': officialSite,
        'patches': patches,
        'stars': stars,
      };

  factory OrionApp.fromMap(Map m) {
    List<String> sl(Object? v) =>
        [for (final e in (v as List? ?? const [])) '$e'];
    return OrionApp(
      id: '${m['id'] ?? ''}',
      name: '${m['name'] ?? 'Unknown App'}',
      description: '${m['description'] ?? ''}',
      icon: '${m['icon'] ?? ''}',
      version: '${m['version'] ?? 'Latest'}',
      latestVersion: '${m['latestVersion'] ?? 'Latest'}',
      downloadUrl: '${m['downloadUrl'] ?? '#'}',
      variants: [
        for (final v in (m['variants'] as List? ?? const []))
          if (v is Map) OrionVariant.fromMap(v)
      ],
      availableVersions: [
        for (final v in (m['availableVersions'] as List? ?? const []))
          if (v is Map) OrionVersionOption.fromMap(v)
      ],
      repoUrl: '${m['repoUrl'] ?? ''}',
      githubRepo: '${m['githubRepo'] ?? ''}',
      gitlabRepo: '${m['gitlabRepo'] ?? ''}',
      codebergRepo: '${m['codebergRepo'] ?? ''}',
      gitlabDomain: '${m['gitlabDomain'] ?? ''}',
      releaseKeyword: '${m['releaseKeyword'] ?? ''}',
      packageName: '${m['packageName'] ?? ''}',
      category: '${m['category'] ?? 'Utility'}',
      tags: sl(m['tags']),
      platform: '${m['platform'] ?? 'Android'}',
      size: '${m['size'] ?? ''}',
      author: '${m['author'] ?? 'Unknown'}',
      screenshots: sl(m['screenshots']),
      officialSite: '${m['officialSite'] ?? ''}',
      patches: sl(m['patches']),
      stars: (m['stars'] as num?)?.toInt(),
    );
  }
}

class _SourceInfo {
  final OrionForge forge;
  final String repo;
  final String host;
  const _SourceInfo(this.forge, this.repo, this.host);
}

// ───────── live release lookup (fallback when the mirror has no entry) ─────

class OrionAsset {
  final String name;
  final String url;
  final int size; // bytes, 0 = unknown
  final String arch; // Orion label
  final String sha256; // hex, '' = not published

  const OrionAsset({
    required this.name,
    required this.url,
    required this.arch,
    this.size = 0,
    this.sha256 = '',
  });

  Map<String, dynamic> toMap() =>
      {'name': name, 'url': url, 'size': size, 'arch': arch, 'sha256': sha256};

  factory OrionAsset.fromMap(Map m) => OrionAsset(
        name: '${m['name'] ?? ''}',
        url: '${m['url'] ?? ''}',
        size: (m['size'] as num?)?.toInt() ?? 0,
        arch: '${m['arch'] ?? ''}',
        sha256: '${m['sha256'] ?? ''}',
      );
}

class OrionRelease {
  final OrionForge forge;
  final String tag;
  final String version;
  final String name;
  final String notes;
  final DateTime? publishedAt;
  final bool prerelease;
  final String pageUrl;
  final List<OrionAsset> assets;

  const OrionRelease({
    required this.forge,
    required this.tag,
    required this.version,
    this.name = '',
    this.notes = '',
    this.publishedAt,
    this.prerelease = false,
    this.pageUrl = '',
    this.assets = const [],
  });

  OrionRelease withAssets(List<OrionAsset> a) => OrionRelease(
        forge: forge,
        tag: tag,
        version: version,
        name: name,
        notes: notes,
        publishedAt: publishedAt,
        prerelease: prerelease,
        pageUrl: pageUrl,
        assets: a,
      );

  Map<String, dynamic> toMap() => {
        'forge': forge.name,
        'tag': tag,
        'version': version,
        'name': name,
        'notes': notes,
        'publishedAt': publishedAt?.millisecondsSinceEpoch ?? 0,
        'prerelease': prerelease,
        'pageUrl': pageUrl,
        'assets': assets.map((a) => a.toMap()).toList(),
      };

  factory OrionRelease.fromMap(Map m) {
    final at = (m['publishedAt'] as num?)?.toInt() ?? 0;
    return OrionRelease(
      forge: _forgeFromName('${m['forge'] ?? ''}'),
      tag: '${m['tag'] ?? ''}',
      version: '${m['version'] ?? ''}',
      name: '${m['name'] ?? ''}',
      notes: '${m['notes'] ?? ''}',
      publishedAt: at > 0 ? DateTime.fromMillisecondsSinceEpoch(at) : null,
      prerelease: m['prerelease'] == true,
      pageUrl: '${m['pageUrl'] ?? ''}',
      assets: [
        for (final a in (m['assets'] as List? ?? const []))
          if (a is Map) OrionAsset.fromMap(a)
      ],
    );
  }
}

/// What the downloader needs to start: one concrete file.
class OrionInstallPlan {
  final String url;
  final bool direct; // false -> still needs LinkResolver
  final String version;
  final String stream;
  final String assetName;
  final String arch;
  final int size;
  final String sha256;

  const OrionInstallPlan({
    required this.url,
    required this.version,
    this.direct = true,
    this.stream = 'Stable',
    this.assetName = '',
    this.arch = '',
    this.size = 0,
    this.sha256 = '',
  });
}

// ───────── storefront ─────────────────────────────────────────────────────

enum OrionCollectionType {
  hero,
  swimlane,
  bundle,
  recommendationBundles,
  categoryCards,
  sortedGrid,
  ranked,
}

class OrionCategoryCard {
  final String id;
  final String label;
  final String icon; // Font Awesome name as in Orion's config
  final int count;
  final String accent; // #rrggbb
  final List<String> gradient;
  const OrionCategoryCard({
    required this.id,
    required this.label,
    required this.icon,
    required this.count,
    required this.accent,
    required this.gradient,
  });
}

class OrionBundle {
  final String id;
  final String title;
  final String description;
  final List<String> appIds;
  final List<OrionApp> apps;
  final String? color;
  final String? badge;
  final String? icon;
  final String monogram;
  const OrionBundle({
    required this.id,
    required this.title,
    required this.description,
    required this.appIds,
    this.apps = const [],
    this.color,
    this.badge,
    this.icon,
    this.monogram = 'B',
  });
}

class OrionCollection {
  final String id;
  final String title;
  final OrionCollectionType type;
  final String? subtitle;
  final String? filter;
  final String? animation;
  final List<OrionApp> apps;
  final List<OrionBundle> bundles;
  final List<OrionCategoryCard> categoryCards;
  final int? totalAppCount;
  const OrionCollection({
    required this.id,
    required this.title,
    required this.type,
    this.subtitle,
    this.filter,
    this.animation,
    this.apps = const [],
    this.bundles = const [],
    this.categoryCards = const [],
    this.totalAppCount,
  });
}

/// `storefrontModules` entry of Orion's config.json.
class OrionModule {
  final String id;
  final String type;
  final String title;
  final String? subtitle;
  final String? platform;
  final double? insertAfterCategory;
  final String? animation;
  final List<String>? appIds;
  final List<OrionBundleConfig>? bundles;
  const OrionModule({
    this.id = '',
    this.type = '',
    this.title = '',
    this.subtitle,
    this.platform,
    this.insertAfterCategory,
    this.animation,
    this.appIds,
    this.bundles,
  });

  factory OrionModule.fromJson(Map m) => OrionModule(
        id: '${m['id'] ?? ''}',
        type: '${m['type'] ?? ''}',
        title: '${m['title'] ?? ''}',
        subtitle: m['subtitle']?.toString(),
        platform: m['platform']?.toString(),
        insertAfterCategory: (m['insertAfterCategory'] as num?)?.toDouble(),
        animation: m['animation']?.toString(),
        appIds: m['appIds'] is List
            ? [for (final e in m['appIds'] as List) '$e']
            : null,
        bundles: m['bundles'] is List
            ? [
                for (final b in m['bundles'] as List)
                  if (b is Map) OrionBundleConfig.fromJson(b)
              ]
            : null,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'title': title,
        'subtitle': subtitle,
        'platform': platform,
        'insertAfterCategory': insertAfterCategory,
        'animation': animation,
        'appIds': appIds,
        'bundles': bundles?.map((b) => b.toJson()).toList(),
      };
}

class OrionBundleConfig {
  final String id;
  final String title;
  final String? description;
  final List<String> appIds;
  final String? color;
  final String? badge;
  final String? icon;
  final String? monogram;
  const OrionBundleConfig({
    this.id = '',
    this.title = '',
    this.description,
    this.appIds = const [],
    this.color,
    this.badge,
    this.icon,
    this.monogram,
  });

  factory OrionBundleConfig.fromJson(Map m) => OrionBundleConfig(
        id: '${m['id'] ?? ''}',
        title: '${m['title'] ?? ''}',
        description: m['description']?.toString(),
        appIds: [for (final e in (m['appIds'] as List? ?? const [])) '$e'],
        color: m['color']?.toString(),
        badge: m['badge']?.toString(),
        icon: m['icon']?.toString(),
        monogram: m['monogram']?.toString(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'description': description,
        'appIds': appIds,
        'color': color,
        'badge': badge,
        'icon': icon,
        'monogram': monogram,
      };
}

/// Orion's remote `config.json` (only the parts this store uses).
class OrionConfig {
  final String appsJsonUrl;
  final String? mirrorJsonUrl;
  final bool maintenanceMode;
  final String? maintenanceMessage;
  final String? announcement;
  final List<OrionModule> modules;
  const OrionConfig({
    this.appsJsonUrl = '',
    this.mirrorJsonUrl,
    this.maintenanceMode = false,
    this.maintenanceMessage,
    this.announcement,
    this.modules = const [],
  });

  factory OrionConfig.fromJson(Map m) => OrionConfig(
        appsJsonUrl: '${m['appsJsonUrl'] ?? ''}',
        mirrorJsonUrl: m['mirrorJsonUrl']?.toString(),
        maintenanceMode: m['maintenanceMode'] == true,
        maintenanceMessage: m['maintenanceMessage']?.toString(),
        announcement: m['announcement']?.toString(),
        modules: [
          for (final e in (m['storefrontModules'] as List? ?? const []))
            if (e is Map) OrionModule.fromJson(e)
        ],
      );

  Map<String, dynamic> toJson() => {
        'appsJsonUrl': appsJsonUrl,
        'mirrorJsonUrl': mirrorJsonUrl,
        'maintenanceMode': maintenanceMode,
        'maintenanceMessage': maintenanceMessage,
        'announcement': announcement,
        'storefrontModules': modules.map((e) => e.toJson()).toList(),
      };
}
