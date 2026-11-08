import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'orion_logic.dart';

/// Result of one mirror download attempt (sendable between isolates).
class OrionMirrorOut {
  final String status; // ok | notModified | error
  final String etag;
  final Map<String, dynamic>? data; // key -> [release maps]
  const OrionMirrorOut(this.status, this.etag, this.data);
}

class _Job {
  final List<String> urls;
  final String etag;
  final Set<String> wanted;
  const _Job(this.urls, this.etag, this.wanted);
}

/// Downloads mirror.json (~30 MB raw, <2 MB gzipped) and keeps only the repos
/// in [wanted], APK assets only. Runs in its own isolate and walks the file
/// repo by repo, so no 30 MB object tree is ever built (low-RAM phones).
Future<OrionMirrorOut> fetchMirror(
    List<String> urls, String etag, Set<String> wanted) {
  return Isolate.run(() => _run(_Job(urls, etag, wanted)));
}

Future<OrionMirrorOut> _run(_Job job) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10)
    ..autoUncompress = true;
  final dead = <String>{};
  try {
    for (var i = 0; i < job.urls.length; i++) {
      final url = job.urls[i];
      final host = Uri.tryParse(url)?.host ?? '';
      if (dead.contains(host)) continue;
      try {
        final req = await client.getUrl(Uri.parse(url));
        req.headers.set(HttpHeaders.acceptEncodingHeader, 'gzip');
        req.headers.set(HttpHeaders.userAgentHeader, 'DarkStore');
        if (job.etag.isNotEmpty && i == 0) {
          req.headers.set(HttpHeaders.ifNoneMatchHeader, job.etag);
        }
        final res = await req.close().timeout(const Duration(seconds: 30));
        if (res.statusCode == 304) {
          await res.drain<void>();
          return OrionMirrorOut('notModified', job.etag, null);
        }
        if (res.statusCode != 200) {
          await res.drain<void>();
          continue;
        }
        final b = BytesBuilder(copy: false);
        // stall timeout between chunks, not a cap on the whole download
        await for (final chunk in res.timeout(const Duration(seconds: 25))) {
          b.add(chunk);
        }
        final data = parseMirrorBytes(b.takeBytes(), job.wanted);
        return OrionMirrorOut(
            'ok', res.headers.value(HttpHeaders.etagHeader) ?? '', data);
      } catch (_) {
        dead.add(host);
      }
    }
    return const OrionMirrorOut('error', '', null);
  } finally {
    client.close(force: true);
  }
}

bool _ws(int c) => c == 0x20 || c == 0x0A || c == 0x0D || c == 0x09;

/// Top-level entries of a JSON object as (key, valueStart, valueEnd).
Iterable<(String, int, int)> topLevelEntries(Uint8List b) sync* {
  final n = b.length;
  var i = 0;
  while (i < n && b[i] != 0x7B) {
    i++;
  }
  i++;
  while (i < n) {
    while (i < n && (_ws(b[i]) || b[i] == 0x2C)) {
      i++;
    }
    if (i >= n || b[i] == 0x7D || b[i] != 0x22) return;
    final ks = i;
    i++;
    while (i < n && b[i] != 0x22) {
      if (b[i] == 0x5C) i++;
      i++;
    }
    i++;
    final String key;
    try {
      key = jsonDecode(utf8.decode(Uint8List.sublistView(b, ks, i))) as String;
    } catch (_) {
      return;
    }
    while (i < n && (_ws(b[i]) || b[i] == 0x3A)) {
      i++;
    }
    final vs = i;
    if (i >= n) return;
    final c = b[i];
    if (c == 0x7B || c == 0x5B) {
      var depth = 0;
      var inStr = false;
      while (i < n) {
        final x = b[i];
        if (inStr) {
          if (x == 0x5C) {
            i++;
          } else if (x == 0x22) {
            inStr = false;
          }
        } else if (x == 0x22) {
          inStr = true;
        } else if (x == 0x7B || x == 0x5B) {
          depth++;
        } else if (x == 0x7D || x == 0x5D) {
          depth--;
          if (depth == 0) {
            i++;
            break;
          }
        }
        i++;
      }
    } else if (c == 0x22) {
      i++;
      while (i < n && b[i] != 0x22) {
        if (b[i] == 0x5C) i++;
        i++;
      }
      i++;
    } else {
      while (i < n && b[i] != 0x2C && b[i] != 0x7D) {
        i++;
      }
    }
    yield (key, vs, i);
  }
}

/// Decodes only the wanted repos; everything else is skipped unparsed.
Map<String, dynamic> parseMirrorBytes(Uint8List b, Set<String> wanted) {
  final out = <String, dynamic>{};
  for (final (key, s, e) in topLevelEntries(b)) {
    final k = key.toLowerCase();
    if (wanted.isNotEmpty && !wanted.contains(k)) continue;
    try {
      final v = jsonDecode(utf8.decode(Uint8List.sublistView(b, s, e)));
      final rel = OrionMirrorRelease.fromMirrorValue(v);
      if (rel != null && rel.isNotEmpty) {
        out[k] = [for (final r in rel) r.toMap()];
      }
    } catch (_) {}
  }
  return out;
}

Map<String, List<OrionMirrorRelease>> mirrorFromMaps(Map data) => {
      for (final e in data.entries)
        '${e.key}': [
          for (final r in (e.value as List))
            if (r is Map) OrionMirrorRelease.fromMap(r)
        ]
    };
