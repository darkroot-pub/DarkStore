import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:darkroot/widgets/app_icon.dart';
import 'package:darkroot/widgets/rank_badge.dart';

void main() {
  testWidgets('rank badge shows the number and says its rank to screen readers', (t) async {
    await t.pumpWidget(const MaterialApp(
      home: Scaffold(body: Row(children: [RankBadge(1), RankBadge(2), RankBadge(3), RankBadge(12)])),
    ));
    expect(find.text('1'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    // read the label off the widget itself: does not depend on how the semantics tree merges nodes
    Finder labelled(String l) =>
        find.byWidgetPredicate((w) => w is Semantics && w.properties.label == l);
    expect(labelled('Rank 1'), findsOneWidget);
    expect(labelled('Rank 3'), findsOneWidget);
    expect(labelled('Rank 12'), findsOneWidget);
    expect(t.getSize(find.byType(RankBadge).first), const Size(RankBadge.width, RankBadge.height));
  });

  testWidgets('an app without an icon gets a monogram, not the grey robot', (t) async {
    await t.pumpWidget(const MaterialApp(
      home: Scaffold(body: AppIcon(url: '', name: 'picsart premium', size: 64)),
    ));
    expect(find.text('P'), findsOneWidget);
    expect(find.byIcon(Icons.android), findsNothing);
  });

  testWidgets('monogram survives an empty name', (t) async {
    await t.pumpWidget(const MaterialApp(
      home: Scaffold(body: AppMonogram(name: '  ')),
    ));
    expect(find.text('?'), findsOneWidget);
  });
}
