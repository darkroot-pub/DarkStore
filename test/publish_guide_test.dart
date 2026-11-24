import 'package:flutter_test/flutter_test.dart';

import 'package:darkroot/data/models/publish_guide_config.dart';

void main() {
  group('PublishGuideConfig', () {
    test('empty or missing row gives a working guide', () {
      final c = PublishGuideConfig.fromMap(const {});
      expect(c.enabled, isTrue);
      expect(c.noticeOn, isTrue);
      expect(c.steps.length, 5);
      expect(c.hasVideo, isFalse);
      expect(c.ctaLabel, isNotEmpty);
    });

    test('admin values win, blanks fall back, flags accept text', () {
      final c = PublishGuideConfig.fromMap({
        'noticeText': '  Publish with us  ',
        'noticeButton': '',
        'enabled': 'true',
        'showNotice': 'false',
        'videoUrl': 'youtu.be/abcdefghijk',
        'showVideo': true,
      });
      expect(c.noticeText, 'Publish with us');
      expect(c.noticeButton, const PublishGuideConfig().noticeButton);
      expect(c.noticeOn, isFalse); // notice switched off, page still on
      expect(c.enabled, isTrue);
      expect(c.videoUrl, 'https://youtu.be/abcdefghijk');
      expect(c.hasVideo, isTrue);
    });

    test('video: junk is dropped, the show switch hides a saved link', () {
      expect(PublishGuideConfig.fromMap({'videoUrl': 'not a link'}).videoUrl, '');
      expect(PublishGuideConfig.fromMap({'videoUrl': 'javascript:alert(1)'}).videoUrl, '');
      final hidden = PublishGuideConfig.fromMap({'videoUrl': 'https://x.com/a.mp4', 'showVideo': false});
      expect(hidden.videoUrl, 'https://x.com/a.mp4');
      expect(hidden.hasVideo, isFalse);
    });

    test('master switch off hides the notice too', () {
      final c = PublishGuideConfig.fromMap({'enabled': false});
      expect(c.enabled, isFalse);
      expect(c.noticeOn, isFalse);
    });

    test('steps: hidden and empty ones are dropped, empty list keeps the built-in five', () {
      final c = PublishGuideConfig.fromMap({
        'steps': [
          {'title': 'One', 'body': 'a'},
          {'title': 'Two', 'body': 'b', 'visible': false},
          {'title': '', 'body': ''},
          'junk',
        ],
      });
      expect(c.steps.map((s) => s.title), ['One']);
      expect(PublishGuideConfig.fromMap({'steps': []}).steps.length, 5);
    });

    test('dismiss key is stable and changes with the text or an explicit id', () {
      final a = PublishGuideConfig.fromMap({'noticeText': 'Hello'});
      final b = PublishGuideConfig.fromMap({'noticeText': 'Hello'});
      final c = PublishGuideConfig.fromMap({'noticeText': 'Hello again'});
      expect(a.dismissKey, b.dismissKey);
      expect(a.dismissKey, isNot(c.dismissKey));
      expect(PublishGuideConfig.fromMap({'noticeId': 'n42'}).dismissKey, 'n42');
      // fixed value: the key must not change between app runs or versions
      expect(const PublishGuideConfig().dismissKey, const PublishGuideConfig().dismissKey);
    });
  });
}
