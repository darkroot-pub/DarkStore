import 'package:flutter_test/flutter_test.dart';
import 'package:darkroot/core/utils/image_url.dart';
import 'package:darkroot/data/models/app_model.dart';
import 'package:darkroot/widgets/category_shelves.dart';
import 'package:darkroot/widgets/app_bundles.dart';
import 'package:darkroot/widgets/new_arrivals.dart';
import 'package:darkroot/widgets/apk_link_check.dart';

void main() {
  AppModel app(String id, String cat) =>
      AppModel(id: id, name: id, packageName: id, category: cat);

  group('direct APK links (same rules as the security backend)', () {
    test('share links become direct links', () {
      expect(ApkLink.normalize('https://drive.google.com/file/d/ABCDEFGHIJK1234/view?usp=sharing'),
          'https://drive.usercontent.google.com/download?id=ABCDEFGHIJK1234&export=download&confirm=t');
      expect(ApkLink.normalize('https://www.dropbox.com/s/abc/app.apk?dl=0'),
          'https://www.dropbox.com/s/abc/app.apk?dl=1');
      expect(ApkLink.normalize('https://github.com/o/r/blob/main/app.apk'),
          'https://github.com/o/r/raw/main/app.apk');
    });
    test('refused links explain why', () {
      expect(ApkLink.validate('https://github.com/o/r/releases/download/v1/app.apk'), isNull);
      expect(ApkLink.validate('http://a.com/x.apk'), contains('https'));
      expect(ApkLink.validate('https://www.mediafire.com/file/x'), contains('MediaFire'));
      expect(ApkLink.validate('https://192.168.1.5/a.apk'), contains('private'));
      expect(ApkLink.validate('https://user:pw@host.com/a.apk'), contains('user name'));
    });
  });

  group('new arrivals', () {
    test('relative dates', () {
      final now = DateTime.now().millisecondsSinceEpoch;
      expect(addedAgo(0), '');
      expect(addedAgo(now), 'Added today');
      expect(addedAgo(now - const Duration(days: 1, hours: 2).inMilliseconds), 'Added yesterday');
      expect(addedAgo(now - const Duration(days: 5).inMilliseconds), 'Added 5 days ago');
      expect(addedAgo(now - const Duration(days: 21).inMilliseconds), 'Added 3 weeks ago');
    });
  });

  group('bundles', () {
    test('built from keywords, DarkStore picks first, 4+ apps each', () {
      final ds = [
        for (var i = 0; i < 5; i++)
          AppModel(
              id: 'd$i',
              name: 'App $i',
              packageName: 'p$i',
              category: 'Privacy',
              logo: 'https://a.com/$i.png')
      ];
      final b = buildBundles(ds: ds, orion: const [], fd: const []);
      expect(b.first.id, 'picks');
      expect(b.any((e) => e.id == 'privacy'), isTrue);
      expect(b.every((e) => e.full.length >= 4 && e.cover.isNotEmpty), isTrue);
    });
    test('no bundle without enough apps', () {
      final b = buildBundles(ds: const [], orion: const [], fd: const []);
      expect(b, isEmpty);
    });
  });

  group('shelves', () {
    test('groups by category, biggest first, needs 4 apps', () {
      final ds = [for (var i = 0; i < 5; i++) app('d$i', 'Tools')];
      final orion = [
        for (var i = 0; i < 6; i++) app('orion_$i', 'Media'),
        app('orion_x', 'Rare'),
      ];
      final s = buildCategoryShelves(ds: ds, orion: orion, fd: const []);
      expect(s.map((e) => e.title), ['Top in Media', 'Top in Tools']);
      expect(s.first.full.length, 6);
    });
    test('preview keeps 12 and F-Droid gets room', () {
      final ds = [for (var i = 0; i < 20; i++) app('d$i', 'Tools')];
      final fd = [for (var i = 0; i < 5; i++) app('fdroid_$i', 'Tools')];
      final s = buildCategoryShelves(ds: ds, orion: const [], fd: fd).first;
      expect(s.preview.length, 12);
      expect(s.full.length, 25);
    });
    test('selected category gives one shelf per source', () {
      final s = buildSourceShelves('Tools',
          ds: [app('d1', 'Tools')],
          orion: const [],
          fd: [app('fdroid_1', 'Tools')]);
      expect(s.length, 2);
    });
  });

  group('normalizeImageUrl', () {
    test('plain link unchanged', () {
      expect(normalizeImageUrl('https://a.com/p.png'), 'https://a.com/p.png');
    });
    test('protocol-relative and bare host', () {
      expect(normalizeImageUrl('//i.ibb.co/x/y.png'), 'https://i.ibb.co/x/y.png');
      expect(normalizeImageUrl('i.ibb.co/x/y.png'), 'https://i.ibb.co/x/y.png');
    });
    test('http upgraded on known hosts', () {
      expect(normalizeImageUrl('http://i.ibb.co/x.png'), 'https://i.ibb.co/x.png');
    });
    test('markdown and angle brackets', () {
      expect(normalizeImageUrl('![x](https://a.com/p.png)'), 'https://a.com/p.png');
      expect(normalizeImageUrl('<https://a.com/p.png>'), 'https://a.com/p.png');
    });
    test('github blob -> raw', () {
      expect(normalizeImageUrl('https://github.com/o/r/blob/main/a/b.png'),
          'https://raw.githubusercontent.com/o/r/main/a/b.png');
    });
    test('imgur page -> direct', () {
      expect(normalizeImageUrl('https://imgur.com/AbC123x'),
          'https://i.imgur.com/AbC123x.jpg');
    });
    test('dropbox -> raw=1', () {
      expect(normalizeImageUrl('https://www.dropbox.com/s/abc/pic.png?dl=0'),
          'https://www.dropbox.com/s/abc/pic.png?raw=1');
    });
    test('drive -> thumbnail', () {
      expect(normalizeImageUrl('https://drive.google.com/file/d/ABC123/view'),
          'https://drive.google.com/thumbnail?id=ABC123&sz=w1200');
    });
  });
}
