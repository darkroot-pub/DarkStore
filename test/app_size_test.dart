import 'package:flutter_test/flutter_test.dart';

import 'package:darkroot/core/utils/app_size.dart';

void main() {
  group('AppSize.parse', () {
    test('plain numbers are MB', () {
      expect(AppSize.parse('18')!.label, '18 MB');
      expect(AppSize.parse('18.5')!.label, '18.5 MB');
      expect(AppSize.parse('18,5')!.label, '18.5 MB');
      expect(AppSize.parse(' 7.04 ')!.label, '7 MB');
    });
    test('units and spacing', () {
      expect(AppSize.parse('18 MB')!.label, '18 MB');
      expect(AppSize.parse('18mb')!.label, '18 MB');
      expect(AppSize.parse('18 MiB')!.label, '18 MB');
      expect(AppSize.parse('850 kb')!.label, '850 KB');
      expect(AppSize.parse('1.2 GB')!.label, '1.2 GB');
      expect(AppSize.parse('2048 MB')!.label, '2 GB');
      expect(AppSize.parse('1048576 bytes')!.label, '1 MB');
    });
    test('rejects junk and out-of-range values', () {
      for (final bad in ['', 'abc', '-5', '0', '0 MB', '12 parsecs', '5 TB', '99999', '1.2.3']) {
        expect(AppSize.parse(bad), isNull, reason: bad);
      }
    });
    test('mb is exposed for comparisons', () {
      expect(AppSize.parse('1 GB')!.mb, 1024);
      expect(AppSize.parse('512 KB')!.mb, closeTo(0.5, 1e-9));
    });
  });

  group('AppSize.fromBytes / problem', () {
    test('formats a Content-Length', () {
      expect(AppSize.fromBytes(19398656), '18.5 MB');
      expect(AppSize.fromBytes(500 * 1024), '500 KB');
    });
    test('messages', () {
      expect(AppSize.problem(''), contains('Enter'));
      expect(AppSize.problem('abc'), contains('wrong'));
      expect(AppSize.problem('99999'), contains('range'));
      expect(AppSize.problem('18 MB'), isNull);
    });
  });
}
