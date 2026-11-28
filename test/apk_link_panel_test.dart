import 'dart:async';

import 'package:darkroot/widgets/apk_link_check.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The panel checks the pasted link by itself (no "Check link" button) and must never depend on the
/// DarkStore security server: it only opens the link the way the scanner will.
void main() {
  const good = 'https://github.com/o/r/releases/download/v1/app.apk';

  Future<void> mount(
    WidgetTester t,
    TextEditingController c, {
    required ApkProber prober,
    void Function(double)? onSize,
    List<LinkCheckState>? states,
  }) {
    return t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: ApkLinkPanel(
            controller: c,
            onSizeMb: onSize,
            onState: states?.add,
            prober: prober,
          ),
        ),
      ),
    ));
  }

  // A paste lands at once, so the check starts after ~120 ms; typing waits ~650 ms.
  Future<void> settle(WidgetTester t) async {
    await t.pump(const Duration(milliseconds: 700));
    await t.pump(const Duration(milliseconds: 400));
  }

  testWidgets('a pasted working link is checked automatically and reports size and host', (t) async {
    final c = TextEditingController();
    final sizes = <double>[];
    final calls = <String>[];
    await mount(t, c, onSize: sizes.add, prober: (raw) async {
      calls.add(raw);
      return ApkProbe.good(12 * 1048576, 'github.com');
    });

    expect(find.text('Check link'), findsNothing);
    c.text = good;
    await t.pump();
    expect(find.text('Checking your link…'), findsOneWidget);
    await settle(t);

    expect(calls, [good]);
    expect(find.text('Link works · 12.0 MB · github.com'), findsOneWidget);
    expect(sizes, [12.0]);
    expect(find.text('Check link'), findsNothing);
    expect(find.text('Check again'), findsNothing);
    c.dispose();
  });

  testWidgets('a link that does not open the APK says why and offers Try again', (t) async {
    final c = TextEditingController();
    var n = 0;
    await mount(t, c, prober: (_) async {
      n++;
      return ApkProbe.bad('The link opens a web page, not a direct APK download.');
    });
    c.text = good;
    await t.pump();
    await settle(t);

    expect(find.text('This link is not working'), findsOneWidget);
    expect(find.text('The link opens a web page, not a direct APK download.'), findsOneWidget);
    await t.tap(find.text('Try again'));
    await settle(t);
    expect(n, 2);
    c.dispose();
  });

  testWidgets('no internet is a calm note, not a red "wrong link"', (t) async {
    final c = TextEditingController();
    final states = <LinkCheckState>[];
    await mount(t, c, states: states, prober: (_) async => ApkProbe.bad('Could not reach this link.', soft: true));
    c.text = good;
    await t.pump();
    await settle(t);

    expect(find.text('Could not check this link right now'), findsOneWidget);
    expect(find.text('This link is not working'), findsNothing);
    expect(find.textContaining('You can still submit'), findsOneWidget);
    expect(states.last, LinkCheckState.unreachable);
    c.dispose();
  });

  testWidgets('a prober that throws never breaks the form', (t) async {
    final c = TextEditingController();
    await mount(t, c, prober: (_) async => throw StateError('boom'));
    c.text = good;
    await t.pump();
    await settle(t);
    expect(t.takeException(), isNull);
    expect(find.text('Could not check this link right now'), findsOneWidget);
    c.dispose();
  });

  testWidgets('an invalid link is explained at once and never fetched', (t) async {
    final c = TextEditingController();
    var n = 0;
    await mount(t, c, prober: (_) async {
      n++;
      return ApkProbe.good(1, 'x');
    });
    c.text = 'https://www.mediafire.com/file/abc/app.apk';
    await t.pump();
    await settle(t);

    expect(find.text('This link will not work'), findsOneWidget);
    expect(find.textContaining('MediaFire'), findsOneWidget);
    expect(n, 0);
    c.dispose();
  });

  testWidgets('a share link is converted and the panel says so', (t) async {
    final c = TextEditingController();
    final calls = <String>[];
    await mount(t, c, prober: (raw) async {
      calls.add(raw);
      return ApkProbe.good(5 * 1048576, 'dropbox.com');
    });
    c.text = 'https://www.dropbox.com/s/abc/app.apk?dl=0';
    await t.pump();
    expect(find.text('Share link converted to a direct download for you.'), findsOneWidget);
    await settle(t);
    expect(calls, hasLength(1));
    expect(find.text('Share link converted to a direct download for you.'), findsOneWidget);
    c.dispose();
  });

  testWidgets('only the newest check may write its result', (t) async {
    final c = TextEditingController();
    final first = Completer<ApkProbe>();
    var n = 0;
    await mount(t, c, prober: (raw) {
      n++;
      return n == 1 ? first.future : Future.value(ApkProbe.good(3 * 1048576, 'second.example'));
    });
    c.text = good;
    await t.pump(const Duration(milliseconds: 200)); // first check is now in flight
    c.text = 'https://second.example/other.apk';
    await t.pump();
    first.complete(ApkProbe.good(1 * 1048576, 'first.example')); // the stale answer arrives late
    await settle(t);

    expect(find.text('Link works · 3.0 MB · second.example'), findsOneWidget);
    expect(find.textContaining('first.example'), findsNothing);
    c.dispose();
  });

  testWidgets('clearing the field clears the panel', (t) async {
    final c = TextEditingController(text: good);
    await mount(t, c, prober: (_) async => ApkProbe.good(1048576, 'github.com'));
    await settle(t);
    expect(find.textContaining('Link works'), findsOneWidget);
    c.clear();
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Link works'), findsNothing);
    c.dispose();
  });
}
