import '../../../data/models/app_model.dart';
import '../../../data/models/submission_model.dart';

/// Pure rules of the developer panel (no widgets), so they can be unit-tested.

/// Where one of the developer's apps stands.
enum DevAppState { live, upcoming, onHold, suspended, pending }

DevAppState devAppState(AppModel a) {
  if (a.isSuspended) return DevAppState.suspended;
  if (a.isOnHold) return DevAppState.onHold;
  if (a.isUpcoming) return DevAppState.upcoming;
  if (a.isApproved) return DevAppState.live;
  return DevAppState.pending;
}

/// The numbers on the Overview tab.
class DevStats {
  final int apps, live, upcoming, onHold, suspended, inReview, rejected;

  /// Average of the star ratings of live apps that have one (0 when none has).
  final double avgRating;

  const DevStats({
    this.apps = 0,
    this.live = 0,
    this.upcoming = 0,
    this.onHold = 0,
    this.suspended = 0,
    this.inReview = 0,
    this.rejected = 0,
    this.avgRating = 0,
  });

  /// Things only the developer can fix: a rejected submission or a suspended app.
  int get needsYou => rejected + suspended;
}

DevStats computeStats(List<AppModel> apps, List<SubmissionModel> subs) {
  var live = 0, upcoming = 0, onHold = 0, suspended = 0;
  var ratingSum = 0.0, rated = 0;
  for (final a in apps) {
    switch (devAppState(a)) {
      case DevAppState.live:
        live++;
        if (a.rating > 0) {
          ratingSum += a.rating;
          rated++;
        }
      case DevAppState.upcoming:
        upcoming++;
      case DevAppState.onHold:
        onHold++;
      case DevAppState.suspended:
        suspended++;
      case DevAppState.pending:
        break;
    }
  }
  return DevStats(
    apps: apps.length,
    live: live,
    upcoming: upcoming,
    onHold: onHold,
    suspended: suspended,
    inReview: subs.where((s) => s.isPending).length,
    rejected: subs.where((s) => s.isRejected).length,
    avgRating: rated == 0 ? 0 : ratingSum / rated,
  );
}

/// The one thing to suggest on the Overview tab, most urgent first.
enum DevNext { addFirstApp, suspended, fixRejected, waitingReview, resumeHeld, promote }

DevNext nextStep(DevStats s) {
  if (s.apps == 0 && s.inReview == 0 && s.rejected == 0) return DevNext.addFirstApp;
  if (s.suspended > 0) return DevNext.suspended;
  if (s.rejected > 0) return DevNext.fixRejected;
  if (s.inReview > 0) return DevNext.waitingReview;
  if (s.live == 0 && s.onHold > 0) return DevNext.resumeHeld;
  return DevNext.promote;
}

// ---- filters ---------------------------------------------------------------------------------------------------

enum AppFilter { all, live, onHold, attention }

bool appMatches(AppModel a, AppFilter f) {
  final st = devAppState(a);
  switch (f) {
    case AppFilter.all:
      return true;
    case AppFilter.live:
      return st == DevAppState.live || st == DevAppState.upcoming;
    case AppFilter.onHold:
      return st == DevAppState.onHold;
    case AppFilter.attention:
      return st == DevAppState.suspended || st == DevAppState.pending;
  }
}

enum SubFilter { all, review, fix, approved }

bool subMatches(SubmissionModel s, SubFilter f) {
  switch (f) {
    case SubFilter.all:
      return true;
    case SubFilter.review:
      return s.isPending;
    case SubFilter.fix:
      return s.isRejected;
    case SubFilter.approved:
      return s.isApproved;
  }
}

/// Newest first; the ones that need action (rejected, then in review) come before finished ones.
List<SubmissionModel> sortSubmissions(List<SubmissionModel> subs) {
  int rank(SubmissionModel s) => s.isRejected ? 0 : (s.isPending ? 1 : 2);
  final out = [...subs];
  out.sort((a, b) {
    final r = rank(a).compareTo(rank(b));
    return r != 0 ? r : b.createdAt.compareTo(a.createdAt);
  });
  return out;
}

// ---- listing strength ------------------------------------------------------------------------------------------

class ListingCheck {
  final String label;
  final String hint;
  final bool ok;
  const ListingCheck(this.label, this.hint, this.ok);
}

/// How complete an app's store page is, from what is already known about it (no request).
class ListingStrength {
  final List<ListingCheck> checks;
  const ListingStrength(this.checks);

  int get percent => checks.isEmpty ? 0 : (100 * checks.where((c) => c.ok).length / checks.length).round();
  List<ListingCheck> get missing => [for (final c in checks) if (!c.ok) c];
}

ListingStrength listingStrength(AppModel a) {
  return ListingStrength([
    ListingCheck('App icon', 'Add a clear, square icon.', a.logo.trim().startsWith('http')),
    ListingCheck('Description', 'Write at least a few sentences about what the app does.', a.description.trim().length >= 120),
    ListingCheck('Screenshots', 'Add at least 3 screenshots.', a.screenshots.length >= 3),
    ListingCheck('Video', 'A short video link shows the app in action.', a.videoUrl.trim().isNotEmpty),
    ListingCheck("What's new", 'Tell people what changed in this version.', a.changelog.trim().isNotEmpty),
    ListingCheck('Category', 'Pick the category that fits best (not "Other").', a.category.trim().isNotEmpty && a.category.trim().toLowerCase() != 'other'),
  ]);
}

// ---- text ------------------------------------------------------------------------------------------------------

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "5 Dec 2026" from milliseconds since 1970; empty when the time is unknown.
String shortDate(int ms) {
  if (ms <= 0) return '';
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${d.day} ${_months[d.month - 1]} ${d.year}';
}
