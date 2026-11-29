import 'package:darkroot/core/services/update_topics.dart';
import 'package:flutter_test/flutter_test.dart';

/// Update pushes are sent to the topic `app_<package with dots as underscores>` (notifier.py). A phone only
/// receives them when it is subscribed, so the names and the diff rules here must stay exact.
void main() {
  group('topic names', () {
    test('match what the notifier sends to', () {
      expect(UpdateTopics.topicFor('com.mojang.minecraftpe'), 'app_com_mojang_minecraftpe');
      expect(UpdateTopics.topicFor(' org.example.app '), 'app_org_example_app');
      expect(UpdateTopics.topicFor('com.a_b.c-d'), 'app_com_a_b_c-d');
    });

    test('wantedFor drops blanks and duplicates and keeps only valid FCM names', () {
      final w = UpdateTopics.wantedFor(['com.a.b', 'com.a.b', '', '   ', 'bad name!', 'x.y']);
      expect(w, {'app_com_a_b', 'app_x_y'});
    });

    test('wantedFor is capped', () {
      final many = [for (var i = 0; i < 1000; i++) 'com.app.n$i'];
      expect(UpdateTopics.wantedFor(many).length, UpdateTopics.maxTopics);
    });
  });

  group('plan', () {
    test('subscribes to new apps, drops uninstalled ones, leaves the rest', () {
      final p = UpdateTopics.plan({'app_a', 'app_b'}, {'app_b', 'app_c'});
      expect(p.subscribe, {'app_a'});
      expect(p.unsubscribe, {'app_c'});
    });

    test('nothing to do when nothing changed', () {
      expect(UpdateTopics.plan({'app_a'}, {'app_a'}).isEmpty, isTrue);
    });
  });

  group('UpdateTopicSync', () {
    late Set<String> store;
    late List<String> subs, unsubs;
    late int saves;
    Set<String> failing = {};

    UpdateTopicSync make() => UpdateTopicSync(
          subscribe: (t) async {
            if (failing.contains(t)) throw StateError('offline');
            subs.add(t);
          },
          unsubscribe: (t) async {
            if (failing.contains(t)) throw StateError('offline');
            unsubs.add(t);
          },
          load: () async => {...store},
          save: (s) async {
            saves++;
            store = {...s};
          },
        );

    setUp(() {
      store = {};
      subs = [];
      unsubs = [];
      saves = 0;
      failing = {};
    });

    test('first run subscribes to everything wanted and remembers it', () async {
      await make().apply({'app_a', 'app_b'});
      expect(subs.toSet(), {'app_a', 'app_b'});
      expect(unsubs, isEmpty);
      expect(store, {'app_a', 'app_b'});
    });

    test('an uninstalled app is unsubscribed', () async {
      store = {'app_a', 'app_b'};
      await make().apply({'app_a'});
      expect(unsubs, ['app_b']);
      expect(subs, isEmpty);
      expect(store, {'app_a'});
    });

    test('turning update notifications off drops every topic', () async {
      store = {'app_a', 'app_b'};
      await make().apply(<String>{});
      expect(unsubs.toSet(), {'app_a', 'app_b'});
      expect(store, isEmpty);
    });

    test('no change = no network call and no write', () async {
      store = {'app_a'};
      await make().apply({'app_a'});
      expect(subs, isEmpty);
      expect(unsubs, isEmpty);
      expect(saves, 0);
    });

    test('a failed call is not remembered, so it is tried again next time', () async {
      failing = {'app_b'};
      await make().apply({'app_a', 'app_b'});
      expect(store, {'app_a'});
      failing = {};
      subs.clear();
      await make().apply({'app_a', 'app_b'});
      expect(subs, ['app_b']);
      expect(store, {'app_a', 'app_b'});
    });
  });
}
