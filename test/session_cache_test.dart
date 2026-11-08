import 'package:flutter_test/flutter_test.dart';

import 'package:darkroot/core/session/session_store.dart';

void main() {
  group('SessionSnapshot', () {
    test('survives a round trip', () {
      const s = SessionSnapshot('uid1', 'a@b.com', 'Ann', 'https://x/p.png', 123);
      final back = SessionSnapshot.fromJson(s.toJson());
      expect(back, isNotNull);
      expect(back!.uid, 'uid1');
      expect(back.email, 'a@b.com');
      expect(back.name, 'Ann');
      expect(back.photo, 'https://x/p.png');
      expect(back.savedAt, 123);
    });

    test('rubbish or empty data is ignored, never a crash', () {
      expect(SessionSnapshot.fromJson(null), isNull);
      expect(SessionSnapshot.fromJson('text'), isNull);
      expect(SessionSnapshot.fromJson({'email': 'a@b.com'}), isNull); // no uid
      expect(SessionSnapshot.fromJson({'uid': ''}), isNull);
    });
  });
}
