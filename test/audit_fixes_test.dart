import 'package:flutter_test/flutter_test.dart';

import 'package:darkroot/core/utils/video_utils.dart';
import 'package:darkroot/data/models/announce_config.dart';
import 'package:darkroot/data/models/update_config.dart';

void main() {
  group('UpdateConfig.forceUpdate', () {
    test('accepts booleans and string flags from Realtime Database', () {
      expect(UpdateConfig.fromMap({'forceUpdate': true}).forceUpdate, isTrue);
      expect(UpdateConfig.fromMap({'forceUpdate': 'true'}).forceUpdate, isTrue);
      expect(UpdateConfig.fromMap({'forceUpdate': '1'}).forceUpdate, isTrue);
      expect(UpdateConfig.fromMap({'forceUpdate': 'TRUE'}).forceUpdate, isTrue);
    });

    test('rejects false and unknown values', () {
      expect(UpdateConfig.fromMap({'forceUpdate': false}).forceUpdate, isFalse);
      expect(UpdateConfig.fromMap({'forceUpdate': 'false'}).forceUpdate, isFalse);
      expect(UpdateConfig.fromMap({'forceUpdate': '0'}).forceUpdate, isFalse);
      expect(UpdateConfig.fromMap({}).forceUpdate, isFalse);
    });
  });

  group('AnnounceConfig stable dismissal id', () {
    test('same text gives the same id across process runs', () {
      final a = AnnounceConfig.fromMap({'text': 'Hello world'});
      final b = AnnounceConfig.fromMap({'text': 'Hello world'});
      expect(a.id, b.id);
      expect(a.id, isNot('Hello world'.hashCode.toString()));
    });

    test('explicit id wins', () {
      expect(AnnounceConfig.fromMap({'text': 'Hi', 'id': 'promo-7'}).id,
          'promo-7');
    });
  });

  group('youtubeIdFromUrl', () {
    test('accepts valid ids from common URL shapes', () {
      expect(youtubeIdFromUrl('https://youtu.be/dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
      expect(youtubeIdFromUrl('https://youtube.com/watch?v=dQw4w9WgXcQ'),
          'dQw4w9WgXcQ');
      expect(youtubeIdFromUrl('https://youtube.com/embed/dQw4w9WgXcQ'),
          'dQw4w9WgXcQ');
      expect(youtubeIdFromUrl('https://youtube.com/shorts/dQw4w9WgXcQ'),
          'dQw4w9WgXcQ');
    });

    test('rejects invalid ids and non-YouTube hosts', () {
      expect(youtubeIdFromUrl('https://youtube.com/embed/abcdefghij!'), isNull);
      expect(youtubeIdFromUrl('https://example.com/shorts/abcdefghijk'), isNull);
      expect(youtubeIdFromUrl('not a url'), isNull);
    });
  });
}
