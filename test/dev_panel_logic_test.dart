import 'package:flutter_test/flutter_test.dart';

import 'package:darkroot/data/models/app_model.dart';
import 'package:darkroot/data/models/submission_model.dart';
import 'package:darkroot/features/developer_panel/data/dev_panel_logic.dart';

AppModel app({
  String id = 'a',
  bool approved = true,
  bool suspended = false,
  bool hold = false,
  bool upcoming = false,
  double rating = 0,
  String logo = 'https://x.test/i.png',
  String description = '',
  List<String> shots = const [],
  String video = '',
  String changelog = '',
  String category = 'Tools',
}) =>
    AppModel(
      id: id,
      name: id,
      packageName: 'p.$id',
      isApproved: approved,
      isSuspended: suspended,
      isOnHold: hold,
      isUpcoming: upcoming,
      rating: rating,
      logo: logo,
      description: description,
      screenshots: shots,
      videoUrl: video,
      changelog: changelog,
      category: category,
    );

SubmissionModel sub(String id, String status, {int at = 0}) =>
    SubmissionModel(id: id, status: status, createdAt: at);

void main() {
  group('devAppState', () {
    test('suspended beats everything, then hold, then upcoming, then live, else pending', () {
      expect(devAppState(app(suspended: true, hold: true)), DevAppState.suspended);
      expect(devAppState(app(hold: true)), DevAppState.onHold);
      expect(devAppState(app(upcoming: true)), DevAppState.upcoming);
      expect(devAppState(app()), DevAppState.live);
      expect(devAppState(app(approved: false)), DevAppState.pending);
    });
  });

  group('computeStats', () {
    test('counts each state and averages only rated live apps', () {
      final s = computeStats([
        app(id: '1', rating: 4),
        app(id: '2', rating: 5),
        app(id: '3'), // live, no rating yet: not in the average
        app(id: '4', hold: true, rating: 1), // on hold: not in the average
        app(id: '5', suspended: true),
        app(id: '6', upcoming: true),
      ], [
        sub('a', 'Pending'),
        sub('b', 'Rejected'),
        sub('c', 'Rejected'),
        sub('d', 'Approved'),
      ]);
      expect(s.apps, 6);
      expect(s.live, 3);
      expect(s.onHold, 1);
      expect(s.suspended, 1);
      expect(s.upcoming, 1);
      expect(s.inReview, 1);
      expect(s.rejected, 2);
      expect(s.needsYou, 3); // 2 rejected + 1 suspended
      expect(s.avgRating, 4.5);
    });

    test('no apps: everything is zero', () {
      final s = computeStats(const [], const []);
      expect(s.apps, 0);
      expect(s.avgRating, 0);
    });
  });

  group('nextStep', () {
    test('most urgent first', () {
      expect(nextStep(const DevStats()), DevNext.addFirstApp);
      expect(nextStep(const DevStats(apps: 1, live: 1, suspended: 1, rejected: 1, inReview: 1)), DevNext.suspended);
      expect(nextStep(const DevStats(apps: 1, live: 1, rejected: 1, inReview: 1)), DevNext.fixRejected);
      expect(nextStep(const DevStats(apps: 1, live: 1, inReview: 1)), DevNext.waitingReview);
      expect(nextStep(const DevStats(apps: 1, onHold: 1)), DevNext.resumeHeld);
      expect(nextStep(const DevStats(apps: 1, live: 1)), DevNext.promote);
    });

    test('a first submission in review is not "add your first app"', () {
      expect(nextStep(const DevStats(inReview: 1)), DevNext.waitingReview);
    });
  });

  group('filters', () {
    test('app filters', () {
      expect(appMatches(app(), AppFilter.live), isTrue);
      expect(appMatches(app(upcoming: true), AppFilter.live), isTrue);
      expect(appMatches(app(hold: true), AppFilter.live), isFalse);
      expect(appMatches(app(hold: true), AppFilter.onHold), isTrue);
      expect(appMatches(app(suspended: true), AppFilter.attention), isTrue);
      expect(appMatches(app(approved: false), AppFilter.attention), isTrue);
      expect(appMatches(app(), AppFilter.all), isTrue);
    });

    test('submission filters and order: rejected, then in review, then finished; newest first inside', () {
      final list = sortSubmissions([
        sub('old-ok', 'Approved', at: 1),
        sub('new-ok', 'Approved', at: 9),
        sub('rev', 'Pending', at: 5),
        sub('bad-old', 'Rejected', at: 2),
        sub('bad-new', 'Rejected', at: 7),
      ]);
      expect(list.map((s) => s.id), ['bad-new', 'bad-old', 'rev', 'new-ok', 'old-ok']);
      expect(subMatches(sub('x', 'Pending'), SubFilter.review), isTrue);
      expect(subMatches(sub('x', 'Rejected'), SubFilter.fix), isTrue);
      expect(subMatches(sub('x', 'Approved'), SubFilter.approved), isTrue);
      expect(subMatches(sub('x', 'Approved'), SubFilter.fix), isFalse);
    });
  });

  group('listingStrength', () {
    test('a bare app is weak and lists what is missing', () {
      final s = listingStrength(app(logo: '', category: 'Other'));
      expect(s.percent, 0);
      expect(s.missing.length, 6);
    });

    test('a complete page is 100 %', () {
      final s = listingStrength(app(
        description: 'x' * 130,
        shots: ['https://a/1.png', 'https://a/2.png', 'https://a/3.png'],
        video: 'https://youtu.be/x',
        changelog: 'Fixed things',
      ));
      expect(s.percent, 100);
      expect(s.missing, isEmpty);
    });

    test('two screenshots are not enough; 130 characters of description are', () {
      final s = listingStrength(app(description: 'x' * 130, shots: ['https://a/1.png', 'https://a/2.png']));
      expect(s.checks.firstWhere((c) => c.label == 'Screenshots').ok, isFalse);
      expect(s.checks.firstWhere((c) => c.label == 'Description').ok, isTrue);
    });
  });

  test('shortDate', () {
    expect(shortDate(0), '');
    expect(shortDate(DateTime(2026, 12, 5).millisecondsSinceEpoch), '5 Dec 2026');
  });
}
