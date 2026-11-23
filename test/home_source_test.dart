import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:darkroot/core/state/source_settings.dart';
import 'package:darkroot/widgets/home_source_bar.dart';

void main() {
  group('HomeSource', () {
    test('worker ids and section visibility', () {
      expect(HomeSource.all.code, -1);
      expect(HomeSource.darkstore.code, 0);
      expect(HomeSource.orion.code, 1);
      expect(HomeSource.fdroid.code, 2);

      expect(HomeSource.all.isStore, isTrue);
      expect(HomeSource.all.isOrion, isTrue);
      expect(HomeSource.all.isFdroid, isTrue);

      expect(HomeSource.darkstore.isStore, isTrue);
      expect(HomeSource.darkstore.isOrion, isFalse);
      expect(HomeSource.darkstore.isFdroid, isFalse);

      expect(HomeSource.orion.isStore, isFalse);
      expect(HomeSource.orion.isOrion, isTrue);
      expect(HomeSource.orion.isFdroid, isFalse);

      expect(HomeSource.fdroid.isStore, isFalse);
      expect(HomeSource.fdroid.isOrion, isFalse);
      expect(HomeSource.fdroid.isFdroid, isTrue);
    });

    test('labels are stable', () {
      expect(HomeSource.values.map((s) => s.label).toList(),
          ['All', 'DarkStore', 'Orion', 'F-Droid']);
    });
  });

  group('source UI', () {
    testWidgets('bar shows four source tabs and reports taps',
        (tester) async {
      HomeSource picked = HomeSource.all;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: HomeSourceBar(
            selected: HomeSource.all,
            counts: const {
              HomeSource.orion: 42,
              HomeSource.fdroid: 1200,
            },
            enabled: const {
              HomeSource.orion: true,
              HomeSource.fdroid: false,
            },
            onChanged: (s) => picked = s,
          ),
        ),
      ));

      for (final source in HomeSource.values) {
        expect(find.text(source.label), findsOneWidget);
      }
      expect(find.text('42'), findsOneWidget);
      expect(find.text('1.2k'), findsOneWidget);

      await tester.tap(find.text('F-Droid'));
      expect(picked, HomeSource.fdroid);
    });

    testWidgets('section header and disabled card render', (tester) async {
      var enabled = false;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              const SourceSectionHeader(
                source: HomeSource.orion,
                count: 42,
              ),
              SourceDisabledCard(
                source: HomeSource.fdroid,
                onEnable: () => enabled = true,
              ),
            ],
          ),
        ),
      ));

      expect(find.text('Orion'), findsOneWidget);
      expect(find.textContaining('F-Droid is off'), findsOneWidget);
      await tester.tap(find.text('Turn on F-Droid'));
      expect(enabled, isTrue);
    });
  });
}
