import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:darkroot/core/l10n/l10n.dart';
import 'package:darkroot/core/l10n/translations.dart';
import 'package:darkroot/core/services/app_prefs.dart';
import 'package:darkroot/theme/app_theme.dart';
import 'package:darkroot/theme/palette.dart';
import 'package:darkroot/widgets/error_view.dart';
import 'package:darkroot/widgets/ui_kit.dart';

void main() {
  const accents = ['', 'blue', 'purple', 'cyan', 'green', 'rose', 'gold'];
  final sets = {
    'light': Pal.light,
    'night': Pal.night,
    'oled': Pal.oled,
  };

  group('palette contrast (WCAG AA, 4.5:1)', () {
    for (final e in sets.entries) {
      test('${e.key}: ink, sub and mute text are readable on the surface', () {
        final s = e.value;
        expect(Pal.contrast(s.ink, s.surface), greaterThanOrEqualTo(4.5));
        expect(Pal.contrast(s.sub, s.surface), greaterThanOrEqualTo(4.5));
        expect(Pal.contrast(s.mute, s.surface), greaterThanOrEqualTo(4.5));
      });
    }

    for (final id in accents) {
      test('accent "${id.isEmpty ? 'teal' : id}": white on the fill, accent text on the surface', () {
        for (final dark in [false, true]) {
          final accent = Pal.accentFor(id, dark: dark);
          expect(Pal.contrast(Pal.fillFor(accent), Colors.white), greaterThanOrEqualTo(4.5),
              reason: 'filled button text, dark=$dark');
          for (final amoled in dark ? [false, true] : [false]) {
            final surface = Pal.setFor(dark: dark, amoled: amoled).surface;
            expect(Pal.contrast(Pal.accentTextFor(accent, dark: dark, amoled: amoled), surface),
                greaterThanOrEqualTo(4.5),
                reason: 'text button / link, dark=$dark amoled=$amoled');
          }
        }
      });
    }

    test('the helpers leave an already readable colour alone', () {
      const navy = Color(0xFF1A2332);
      expect(Pal.darkenFor(navy), navy);
      expect(Pal.lightenFor(Colors.white, bg: Pal.night.surface), Colors.white);
    });
  });

  group('tokens', () {
    test('touch target and scale are what the guidelines ask for', () {
      expect(Hit.min, 48);
      expect(Sp.xs < Sp.sm && Sp.sm < Sp.md && Sp.md < Sp.lg && Sp.lg < Sp.xl, isTrue);
      expect(Rd.sm < Rd.md && Rd.md < Rd.lg && Rd.lg < Rd.xl && Rd.xl < Rd.sheet, isTrue);
    });
  });

  group('AppTheme.build', () {
    for (final dark in [false, true]) {
      test('${dark ? 'dark' : 'light'} theme is Material 3 and every button is 48dp tall', () {
        final t = AppTheme.build(
            brightness: dark ? Brightness.dark : Brightness.light, accentId: '');
        expect(t.useMaterial3, isTrue);
        expect(t.colorScheme.brightness, dark ? Brightness.dark : Brightness.light);
        for (final style in [
          t.filledButtonTheme.style,
          t.elevatedButtonTheme.style,
          t.outlinedButtonTheme.style,
          t.textButtonTheme.style,
        ]) {
          expect(style!.minimumSize!.resolve({})!.height, greaterThanOrEqualTo(48));
        }
        // white text sits on the contrast-safe fill
        expect(Pal.contrast(t.colorScheme.primary, t.colorScheme.onPrimary), greaterThanOrEqualTo(4.5));
        expect(Pal.contrast(t.colorScheme.onSurface, t.colorScheme.surface), greaterThanOrEqualTo(4.5));
      });
    }

    test('OLED keeps a pure black background and builds are cached', () {
      final o = AppTheme.build(brightness: Brightness.dark, amoled: true);
      expect(o.scaffoldBackgroundColor, Colors.black);
      expect(identical(o, AppTheme.build(brightness: Brightness.dark, amoled: true)), isTrue);
      expect(identical(AppTheme.light, AppTheme.build(brightness: Brightness.light)), isTrue);
    });

    test('every Premium accent builds a theme', () {
      for (final id in accents) {
        for (final b in Brightness.values) {
          expect(AppTheme.build(brightness: b, accentId: id).colorScheme.primary, isNotNull);
        }
      }
    });
  });

  group('first-run theme', () {
    test('new installs start dark, installs that finished onboarding keep light', () {
      expect(AppPrefs.defaultThemeKey(existingInstall: false), 'dark');
      expect(AppPrefs.defaultThemeKey(existingInstall: true), 'light');
    });
  });

  group('shared state widgets', () {
    Widget host(Widget child, {Brightness b = Brightness.light}) => MaterialApp(
          theme: AppTheme.build(brightness: b),
          home: Scaffold(body: child),
        );

    testWidgets('EmptyView keeps its old API and shows the message', (t) async {
      await t.pumpWidget(host(const EmptyView(message: 'Nothing here')));
      await t.pumpAndSettle();
      expect(find.text('Nothing here'), findsOneWidget);
      expect(find.byIcon(Icons.inbox_outlined), findsOneWidget);
    });

    testWidgets('DsEmptyState action is a 48dp button that fires', (t) async {
      var taps = 0;
      await t.pumpWidget(host(
        DsEmptyState(
          icon: Icons.search_off_rounded,
          title: 'No matches',
          message: 'Try again',
          actionLabel: 'Clear',
          onAction: () => taps++,
        ),
        b: Brightness.dark,
      ));
      await t.pumpAndSettle();
      expect(find.text('No matches'), findsOneWidget);
      // FilledButton.tonalIcon builds a private subclass of FilledButton, and byType() matches the
      // exact runtime type only, so match by "is a FilledButton" instead.
      final button = find.byWidgetPredicate((w) => w is FilledButton);
      expect(button, findsOneWidget);
      expect(t.getSize(button).height, greaterThanOrEqualTo(48));
      await t.tap(find.text('Clear'));
      expect(taps, 1);
    });

    testWidgets('DsPill and DsCard render and DsCard is at least 48dp tall', (t) async {
      var taps = 0;
      await t.pumpWidget(host(Column(children: [
        const DsPill('New', tone: Color(0xFF00A8C5), icon: Icons.bolt_rounded),
        DsCard(onTap: () => taps++, padding: EdgeInsets.zero, child: const SizedBox(width: 120, height: 10)),
      ])));
      expect(find.text('New'), findsOneWidget);
      expect(t.getSize(find.byType(DsCard)).height, greaterThanOrEqualTo(48));
      await t.tap(find.byType(DsCard));
      expect(taps, 1);
    });
  });

  group('v27 copy', () {
    final keys = kTranslations.keys.where((k) => k.startsWith('ui_') || k.startsWith('maint_'));

    test('new keys exist in every language, never blank', () {
      expect(keys, isNotEmpty);
      for (final k in keys) {
        final row = kTranslations[k]!;
        expect(row.length, kLanguages.length, reason: k);
        for (final v in row) {
          expect(v.trim(), isNotEmpty, reason: k);
        }
      }
    });

    test('every language keeps the same %s placeholders as English', () {
      int n(String v) => RegExp(r'%[sd]').allMatches(v).length;
      for (final k in keys) {
        final row = kTranslations[k]!;
        for (final v in row) {
          expect(n(v), n(row.first), reason: '$k: $v');
        }
      }
    });
  });
}
