import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'orion_arch.dart';
import 'orion_logic.dart';
import 'orion_models.dart';

class _Cached {
  final int at;
  final String etag;
  final OrionRelease? release;
  const _Cached(this.at, this.etag, this.release);
}

class _Fetched {
  final OrionRelease? release;
  final String etag;
  final bool notModified;
  const _Fetched(this.release, this.etag, {this.notModified = false});
}

/// Finds the latest installable release of an app on GitHub, GitLab or
/// Codeberg (Gitea/Forgejo API). Results are cached in memory + on disk
/// (30 min, ETag revalidation) so GitHub's 60 requests/hour limit is never
/// burned; stale data is served when the network or the API fails.
class OrionReleaseResolver {
  OrionReleaseResolver._();
  static final OrionReleaseResolver instance = OrionReleaseResolver._();

  static const _ttl = Duration(minutes: 30);
  static const _file = 'orion_releases_v1.json';

  final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 20),
    receiveTimeout: const Duration(seconds: 25),
    followRedirects: true,
    validateStatus: (_) => true, // status codes are handled below
  ));

  final Map<String, _Cached> _mem = {};
  bool _diskLoaded = false;

  Future<File> _f() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/$_file');
  }

  Future<void> _loadDisk() async {
    if (_diskLoaded) return;
    _diskLoaded = true;
    try {
      final f = await _f();
      if (!await f.exists()) return;
      final m = jsonDecode(await f.readAsString());
      if (m is! Map) return;
      m.forEach((k, v) {
        if (v is! Map) return;
        final r = v['release'];
        _mem['$k'] = _Cached(
          (v['at'] as num?)?.toInt() ?? 0,
          '${v['etag'] ?? ''}',
          r is Map ? OrionRelease.fromMap(r) : null,
        );
      });
    } catch (e) {
      debugPrint('Orion releases cache read: $e');
    }
  }

  Future<void> _saveDisk() async {
    try {
      final out = <String, dynamic>{};
      _mem.forEach((k, c) => out[k] = {
            'at': c.at,
            'etag': c.etag,
            'release': c.release?.toMap(),
          });
      await (await _f()).writeAsString(jsonEncode(out));
    } catch (e) {
      debugPrint('Orion releases cache write: $e');
    }
  }

  /// Latest release with at least one APK, or null when the app has no forge.
  Future<OrionRelease?> latest(OrionApp s,
      {bool force = false, CancelToken? cancel}) async {
    if (s.forge == OrionForge.none || s.repo.isEmpty) return null;
    await _loadDisk();
    final c = _mem[s.appId];
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!force && c != null && now - c.at < _ttl.inMilliseconds) {
      return c.release;
    }
    try {
      final f = await _fetch(s, c?.etag ?? '', cancel);
      if (f.notModified && c != null) {
        _mem[s.appId] = _Cached(now, c.etag, c.release);
        unawaited(_saveDisk());
        return c.release;
      }
      _mem[s.appId] = _Cached(now, f.etag, f.release);
      unawaited(_saveDisk());
      return f.release;
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) rethrow;
      if (c != null) return c.release; // stale beats nothing
      throw OrionException(_friendly(e));
    } on OrionException {
      if (c != null) return c.release;
      rethrow;
    }
  }

  static String _friendly(DioException e) {
    if (e.type == DioExceptionType.connectionError ||
        e.error is SocketException) {
      return 'No internet connection. Check your network and try again.';
    }
    return 'Could not reach the release server. Try again in a moment.';
  }

  Future<_Fetched> _fetch(
      OrionApp s, String etag, CancelToken? cancel) async {
    late final String url;
    final headers = <String, String>{'User-Agent': 'DarkStore'};
    switch (s.forge) {
      case OrionForge.github:
        url = 'https://api.github.com/repos/${s.repo}/releases?per_page=20';
        headers['Accept'] = 'application/vnd.github+json';
        headers['X-GitHub-Api-Version'] = '2022-11-28';
      case OrionForge.codeberg:
        final h = s.host.isEmpty ? 'codeberg.org' : s.host;
        url = 'https://$h/api/v1/repos/${s.repo}/releases?limit=20';
      case OrionForge.gitlab:
        final h = s.host.isEmpty ? 'gitlab.com' : s.host;
        url =
            'https://$h/api/v4/projects/${Uri.encodeComponent(s.repo)}/releases?per_page=20';
      case OrionForge.none:
        return const _Fetched(null, '');
    }
    if (etag.isNotEmpty) headers['If-None-Match'] = etag;

    final r = await _dio.get<String>(url,
        cancelToken: cancel,
        options: Options(headers: headers, responseType: ResponseType.plain));
    final code = r.statusCode ?? 0;
    if (code == 304) return _Fetched(null, etag, notModified: true);
    if (code == 403 || code == 429) {
      throw OrionException(
          '${s.forge.label} is limiting requests right now. Try again in a few minutes.');
    }
    if (code == 404) {
      throw OrionException('This app\'s ${s.forge.label} repository was not found.');
    }
    if (code != 200) {
      throw OrionException('${s.forge.label} answered with HTTP $code.');
    }
    final data = jsonDecode(r.data ?? '[]');
    if (data is! List) throw const OrionException('Unexpected release data.');
    final parsed = <OrionRelease>[];
    for (final e in data) {
      if (e is! Map) continue;
      final rel = s.forge == OrionForge.gitlab
          ? _parseGitLab(e, s)
          : _parseGitea(e, s);
      if (rel != null) parsed.add(rel);
    }
    return _Fetched(_select(parsed, s), r.headers.value('etag') ?? '');
  }

  // ---------- parsing -------------------------------------------------------

  static String _sha(Object? digest) {
    final d = '${digest ?? ''}';
    return d.startsWith('sha256:') ? d.substring(7).toLowerCase() : '';
  }

  /// GitHub and Codeberg/Gitea share the same release shape.
  OrionRelease? _parseGitea(Map r, OrionApp s) {
    if (r['draft'] == true) return null;
    final assets = <OrionAsset>[];
    for (final a in (r['assets'] as List? ?? const [])) {
      if (a is! Map) continue;
      final name = '${a['name'] ?? ''}';
      final url = '${a['browser_download_url'] ?? ''}';
      if (!name.toLowerCase().endsWith('.apk') || !url.startsWith('http')) {
        continue;
      }
      assets.add(OrionAsset(
        name: name,
        url: url,
        size: (a['size'] as num?)?.toInt() ?? 0,
        arch: OrionArch.detect(name),
        sha256: _sha(a['digest']),
      ));
    }
    final tag = '${r['tag_name'] ?? ''}';
    return OrionRelease(
      forge: s.forge,
      tag: tag,
      version: extractVersion(tag) ?? tag,
      name: '${r['name'] ?? ''}',
      notes: '${r['body'] ?? ''}',
      publishedAt:
          DateTime.tryParse('${r['published_at'] ?? r['created_at'] ?? ''}'),
      prerelease: r['prerelease'] == true,
      pageUrl: '${r['html_url'] ?? ''}',
      assets: assets,
    );
  }

  OrionRelease? _parseGitLab(Map r, OrionApp s) {
    final assets = <OrionAsset>[];
    final links = (r['assets'] is Map ? (r['assets'] as Map)['links'] : null);
    for (final l in (links as List? ?? const [])) {
      if (l is! Map) continue;
      final name = '${l['name'] ?? ''}';
      final url = '${l['direct_asset_url'] ?? l['url'] ?? ''}';
      final path = (Uri.tryParse(url)?.path ?? '').toLowerCase();
      if (!url.startsWith('http') ||
          !(name.toLowerCase().endsWith('.apk') || path.endsWith('.apk'))) {
        continue;
      }
      final file = name.toLowerCase().endsWith('.apk')
          ? name
          : path.split('/').last;
      assets.add(OrionAsset(
          name: file, url: url, arch: OrionArch.detect('$name $file')));
    }
    final tag = '${r['tag_name'] ?? ''}';
    final links2 = r['_links'];
    return OrionRelease(
      forge: OrionForge.gitlab,
      tag: tag,
      version: extractVersion(tag) ?? tag,
      name: '${r['name'] ?? ''}',
      notes: '${r['description'] ?? ''}',
      publishedAt:
          DateTime.tryParse('${r['released_at'] ?? r['created_at'] ?? ''}'),
      prerelease: r['upcoming_release'] == true,
      pageUrl: links2 is Map ? '${links2['self'] ?? ''}' : '',
      assets: assets,
    );
  }

  /// Newest stable release that has an APK (monorepo keyword respected);
  /// falls back to a pre-release only when no stable one exists.
  OrionRelease? _select(List<OrionRelease> all, OrionApp s) {
    final kw = s.keyword.toLowerCase();
    final usable = <OrionRelease>[];
    for (final r in all) {
      var assets = r.assets;
      if (kw.isNotEmpty) {
        final byAsset =
            assets.where((a) => a.name.toLowerCase().contains(kw)).toList();
        final byRelease = r.tag.toLowerCase().contains(kw) ||
            r.name.toLowerCase().contains(kw);
        if (byAsset.isNotEmpty) {
          assets = byAsset;
        } else if (!byRelease) {
          continue;
        }
      }
      if (assets.isEmpty) continue;
      usable.add(r.withAssets(assets));
    }
    if (usable.isEmpty) return null;
    return usable.firstWhere((r) => !r.prerelease, orElse: () => usable.first);
  }
}

