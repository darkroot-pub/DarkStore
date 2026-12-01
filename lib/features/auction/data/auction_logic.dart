import 'auction_models.dart';

/// Pure rules of the banner-auction page (no widgets), so they can be unit-tested.
/// They mirror the server (`auction.py`): highest bid wins, a tie goes to the earlier bid, a bid can only be
/// raised (by at least `bidStep`), a first bid is at least `minBid`, and a bid can never exceed the balance.

/// "6d 04h", "3h 12m", "45s".
String leftText(int seconds) {
  if (seconds <= 0) return 'ended';
  final d = seconds ~/ 86400;
  final h = (seconds % 86400) ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  final x = seconds % 60;
  if (d > 0) return '${d}d ${h.toString().padLeft(2, '0')}h';
  if (h > 0) return '${h}h ${m.toString().padLeft(2, '0')}m';
  if (m > 0) return '${m}m ${x.toString().padLeft(2, '0')}s';
  return '${x}s';
}

/// Where this person stands. One value drives the big status card at the top of the page.
enum AuctionPhase { closed, signedOut, noRound, noApps, needAds, canBid, winning, outbid }

/// A one-tap bid amount shown under the bid box.
class QuickBid {
  final String label;
  final int amount;
  const QuickBid(this.label, this.amount);
}

/// A moment in time seen from now: "in 2 days", "in 5 h", "in 40 min".
class Deadline {
  final int seconds;
  const Deadline(this.seconds);

  bool get passed => seconds <= 0;

  /// Less than 12 hours left: worth a warning colour.
  bool get urgent => seconds < 12 * 3600;

  /// "now", "in 2 days", "in 5 h", "in 40 min".
  String get text {
    if (seconds <= 0) return 'now';
    if (seconds >= 48 * 3600) return 'in ${seconds ~/ 86400} days';
    if (seconds >= 3600) return 'in ${seconds ~/ 3600} h';
    final m = (seconds + 59) ~/ 60;
    return 'in $m min';
  }
}

class AuctionRules {
  AuctionRules._();

  /// True when the person holds one of the winning places right now.
  static bool isWinning(AuctionState s) => s.hasBid && s.myBidRank >= 1 && s.myBidRank <= s.slots;

  static AuctionPhase phase(AuctionState s) {
    if (!s.enabled) return AuctionPhase.closed;
    if (!s.loggedIn) return AuctionPhase.signedOut;
    if (!s.hasRound) return AuctionPhase.noRound;
    if (s.myApps.isEmpty && !s.hasBid) return AuctionPhase.noApps;
    if (s.hasBid) return isWinning(s) ? AuctionPhase.winning : AuctionPhase.outbid;
    return s.canBid ? AuctionPhase.canBid : AuctionPhase.needAds;
  }

  /// The smallest amount the server accepts right now: the minimum for a first bid, otherwise the current bid
  /// plus the raise step.
  static int lowestBid(AuctionState s) => s.hasBid ? s.myBidAmount + s.config.bidStep : s.config.minBid;

  /// The smallest bid that would put this person into a winning place right now: one point more than the bid
  /// that holds the last winning place (a tie loses, the earlier bid wins), but never below [lowestBid].
  static int bidToLead(AuctionState s) {
    final floor = lowestBid(s);
    final others = <int>[for (final r in s.board) if (!r.mine) r.amount]..sort((a, b) => b.compareTo(a));
    if (s.slots < 1 || others.length < s.slots) return floor;
    final beat = others[s.slots - 1] + 1;
    return beat > floor ? beat : floor;
  }

  /// How many points the person is missing to bid [amount] (0 when they have enough).
  static int shortBy(AuctionState s, int amount) => amount > s.balance ? amount - s.balance : 0;

  /// How many ads it takes to earn [points] (0 when nothing is missing).
  static int adsFor(int points, int pointsPerAd) {
    if (points <= 0) return 0;
    if (pointsPerAd <= 0) return 0;
    return (points + pointsPerAd - 1) ~/ pointsPerAd;
  }

  /// What is wrong with this bid, in words the person can act on, or null when the server would accept it.
  /// (The server stays the judge; this only saves a round trip and explains the rule before tapping.)
  static String? bidProblem(AuctionState s, {required int? amount, required String? appId}) {
    if (appId == null || appId.isEmpty) return 'Pick the app you want to promote.';
    if (amount == null || amount <= 0) return 'Enter how many points to bid.';
    if (s.hasBid) {
      if (amount < s.myBidAmount) return 'A bid can only be raised, never lowered.';
      if (amount == s.myBidAmount && appId == s.myBidAppId) return 'That is already your bid.';
      if (amount > s.myBidAmount && amount < s.myBidAmount + s.config.bidStep) {
        return 'Raise your bid by at least ${s.config.bidStep} points (${s.myBidAmount + s.config.bidStep} or more).';
      }
    } else if (amount < s.config.minBid) {
      return 'The minimum first bid is ${s.config.minBid} points.';
    }
    if (amount > s.balance) {
      return 'You have ${s.balance} points. Watch more ads to bid higher.';
    }
    return null;
  }

  /// Handy amounts: the lowest allowed, the one that takes the lead, a little more to stay ahead, everything.
  /// Only amounts the person can afford and the server would accept are returned, without duplicates.
  static List<QuickBid> quickBids(AuctionState s) {
    final floor = lowestBid(s);
    final out = <QuickBid>[];
    void add(String label, int amount) {
      if (amount < floor || amount > s.balance) return;
      if (out.any((q) => q.amount == amount)) return;
      out.add(QuickBid(label, amount));
    }

    add(s.hasBid ? 'Raise' : 'Minimum', floor);
    if (!isWinning(s)) {
      final lead = bidToLead(s);
      add('Take the lead', lead);
      add('Stay ahead', lead + s.config.bidStep);
    }
    add('All my points', s.balance);
    return out;
  }

  /// Time between [now] and the ISO time [iso]; null when [iso] is empty or not a date.
  static Deadline? deadlineOf(String iso, DateTime now) {
    final d = DateTime.tryParse(iso);
    if (d == null) return null;
    return Deadline(d.difference(now).inSeconds);
  }
}
