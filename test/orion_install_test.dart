import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:darkroot/data/orion/orion_arch.dart';
import 'package:darkroot/data/orion/orion_logic.dart';
import 'package:darkroot/data/orion/orion_mirror.dart';
import 'package:darkroot/data/orion/orion_models.dart';

Map<String, dynamic> _rel(String tag, List<String> assets,
        {bool pre = false, String date = '2026-01-02T00:00:00Z', String name = ''}) =>
    {
      'tag_name': tag,
      'name': name,
      'prerelease': pre,
      'published_at': date,
      'assets': [
        for (final a in assets)
          {'name': a, 'browser_download_url': 'https://x/$tag/$a', 'size': 1000}
      ],
    };

Map<String, List<OrionMirrorRelease>> _mirror(Map<String, List<Map<String, dynamic>>> m) => {
      for (final e in m.entries)
        e.key: OrionMirrorRelease.fromMirrorValue(e.value)!
    };

void main() {
  group('arch', () {
    test('detect from file names (Orion labels)', () {
      expect(determineArch('app-arm64-v8a-release.apk'), 'ARM64');
      expect(determineArch('app-armeabi-v7a.apk'), 'ARMv7');
      expect(determineArch('app-x86_64.apk'), 'x64');
      expect(determineArch('app-x86.apk'), 'x86');
      expect(determineArch('app-release.apk'), 'Universal');
    });
    test('matching CPU beats universal; other CPUs skipped', () {
      const abis = ['ARM64', 'ARMv7'];
      final v = OrionArch.pickVariant(const [
        OrionVariant(arch: 'Universal', url: 'u'),
        OrionVariant(arch: 'ARM64', url: 'a'),
        OrionVariant(arch: 'x86', url: 'x'),
      ], abis);
      expect(v!.url, 'a');
      expect(
          OrionArch.pickVariant(const [OrionVariant(arch: 'x86', url: 'x')], abis),
          isNull);
    });
    test('user choice wins', () {
      final v = OrionArch.pickVariant(const [
        OrionVariant(arch: 'ARM64', url: 'a'),
        OrionVariant(arch: 'ARMv7', url: 'b'),
      ], ['ARM64', 'ARMv7'], preferred: 'ARMv7');
      expect(v!.url, 'b');
    });
  });

  group('versions', () {
    test('extract / normalize / compare', () {
      expect(extractVersion('app-1.2.3-arm64-v8a-release.apk'), '1.2.3');
      expect(normalizeVersion('v1.10.0-beta+5'), '1.10.0');
      expect(compareVersions('1.10.0', '1.9.9'), greaterThan(0));
      expect(compareVersions('latest', '1.0'), 0);
    });
    test('streams', () {
      expect(detectStream('a.apk', 'nightly-2026', false), 'Nightly');
      expect(detectStream('a-beta.apk', 'v1', false), 'Beta');
      expect(detectStream('a.apk', 'v1', true), 'Beta');
      expect(detectStream('a.apk', 'v1.0', false), 'Stable');
    });
    test('size', () {
      expect(formatSize(null), 'Varies');
      expect(formatSize(1048576), '1 MB');
      expect(formatSize(1572864), '1.5 MB');
    });
  });

  group('catalogue + mirror', () {
    test('sanitize keeps Android, derives forge + mirror key', () {
      final a = sanitizeApp({
        'id': 'x',
        'name': 'X',
        'githubRepo': 'Owner/Repo',
        'downloadUrl': '#',
        'category': 'media',
      })!;
      expect(a.category, 'Media');
      expect(a.forge, OrionForge.github);
      expect(a.mirrorKey, 'github::github.com::owner/repo');
      expect(sanitizeApp({'name': 'P', 'platform': 'windows'})!.platform, 'PC');
    });

    test('processItem attaches every stream and picks Stable by default', () {
      final app = sanitizeApp({'id': 'x', 'name': 'X', 'githubRepo': 'o/r'})!;
      final out = processItem(app, _mirror({
        'github::github.com::o/r': [
          _rel('v2.0.0-beta1', ['x-2.0.0-beta1.apk'], pre: true, date: '2026-03-01T00:00:00Z'),
          _rel('v1.5.0', ['x-1.5.0-universal.apk', 'x-1.5.0-arm64-v8a.apk'], date: '2026-02-01T00:00:00Z'),
          _rel('v1.4.0', ['x-1.4.0.apk'], date: '2026-01-01T00:00:00Z'),
        ]
      }));
      expect(out.availableVersions.map((v) => v.type), ['Stable', 'Beta']);
      expect(out.version, '1.5.0');
      // Universal sorts first, like Orion
      expect(out.variants.first.arch, 'Universal');
      expect(out.optionFor('Beta')!.version, '2.0.0');
      expect(out.optionFor('Nightly')!.type, 'Stable'); // falls back
    });

    test('releaseKeyword filters monorepo assets', () {
      final app = sanitizeApp({
        'id': 'yt', 'name': 'YT', 'githubRepo': 'o/r', 'releaseKeyword': 'youtube'
      })!;
      final out = processItem(app, _mirror({
        'github::github.com::o/r': [
          _rel('all', ['music-1.0.0.apk', 'youtube-2.0.0.apk']),
        ]
      }));
      expect(out.variants.length, 1);
      expect(out.version, '2.0.0');
    });

    test('app without mirror entry is unchanged', () {
      final app = sanitizeApp({'id': 'x', 'name': 'X', 'githubRepo': 'o/r'})!;
      expect(identical(processItem(app, const {}), app), isTrue);
    });
  });

  group('updates', () {
    OrionApp app() => processItem(
        sanitizeApp({'id': 'x', 'name': 'X', 'githubRepo': 'o/r'})!,
        _mirror({
          'github::github.com::o/r': [
            _rel('v2.0.0', ['x-2.0.0.apk']),
          ]
        }));
    test('older installed -> update; same -> none', () {
      expect(hasAvailableUpdate(app(), '1.0.0'), isTrue);
      expect(hasAvailableUpdate(app(), '2.0.0'), isFalse);
      expect(hasAvailableUpdate(app(), null), isFalse);
    });
    test('recorded build stops false updates on odd version names', () {
      const b = OrionInstalledBuild('0.9-store', '2.0.0');
      expect(hasAvailableUpdate(app(), '0.9-store', build: b), isFalse);
    });
  });

  group('mirror stream parser', () {
    test('walks top-level repos and keeps only wanted ones', () {
      final json = jsonEncode({
        'github::github.com::a/b': [_rel('v1', ['a.apk', 'a.zip'])],
        'github::github.com::c/d': [_rel('v9', ['c.apk'])],
        'noise': {'x': '"}{[', 'y': [1, 2, {'z': 'q'}]},
      });
      final out = parseMirrorBytes(
          Uint8List.fromList(utf8.encode(json)), {'github::github.com::a/b'});
      expect(out.keys, ['github::github.com::a/b']);
      final rel = mirrorFromMaps(out)['github::github.com::a/b']!;
      expect(rel.single.assets.map((a) => a.name), ['a.apk']);
    });
  });

  group('storefront', () {
    final apps = [
      for (var i = 0; i < 24; i++)
        OrionApp(
            id: 'a$i',
            name: 'App $i',
            category: i.isEven ? 'Media' : 'Utility',
            tags: i % 3 == 0 ? ['Featured'] : []),
    ];
    test('deterministic per seed; has hero, lanes and category cards', () {
      final a = buildStorefront(apps, seed: 20261103);
      final b = buildStorefront(apps, seed: 20261103);
      expect(a.map((c) => c.id), b.map((c) => c.id));
      expect(a.first.type, OrionCollectionType.hero);
      expect(a.any((c) => c.type == OrionCollectionType.categoryCards), isTrue);
      expect(a.any((c) => c.id == 'cat_media'), isTrue);
    });
    test('search ranks name matches first', () {
      final r = searchApps('app 1', 'All', OrionSort.home, apps);
      expect(r.first.name.toLowerCase().contains('app 1'), isTrue);
    });
  });

  group('branding', () {
    test('Orion wording becomes Dark Store', () {
      expect(brandText('Orion Store picks'), 'Dark Store picks');
      expect(brandText('Best of orion'), 'Best of Dark Store');
      expect(brandText('Featured Today'), 'Featured Today');
      expect(brandTextN(null), isNull);
    });
  });

  group('notes + images', () {
    test('cleanNotes drops boilerplate and links', () {
      const md = '## What\'s Changed\n* Fix **crash** by @bob in #12\n* See [docs](http://x)\n\n## Full Changelog\nhttp://diff';
      final t = cleanNotes(md);
      expect(t, contains('• Fix crash'));
      expect(t, contains('• See docs'));
      expect(t.toLowerCase(), isNot(contains('changelog')));
      expect(t, isNot(contains('http')));
    });
    test('optimizedImageUrl: Play CDN resize, others via proxy', () {
      expect(optimizedImageUrl('https://play-lh.googleusercontent.com/a=w480-h960-rw', width: 256, height: 256),
          'https://play-lh.googleusercontent.com/a=w256-h256-rw');
      expect(optimizedImageUrl('https://x.com/i.png', width: 96), startsWith('https://wsrv.nl/?url='));
    });
    test('rawMirrors expands raw.githubusercontent', () {
      final m = rawMirrors('https://raw.githubusercontent.com/o/r/main/apps.json');
      expect(m.length, 3);
      expect(m[2], 'https://cdn.jsdelivr.net/gh/o/r@main/apps.json');
    });
  });
}
