import 'package:firebase_database/firebase_database.dart';
import '../models/review_model.dart';
import '../../core/constants/app_constants.dart';
import '../../core/errors/app_exception.dart';

class FirebaseReviewDatasource {
  final FirebaseDatabase _db;

  FirebaseReviewDatasource({FirebaseDatabase? database})
      : _db = database ?? FirebaseDatabase.instance;

  DatabaseReference _reviewsForApp(String appId) =>
      _db.ref('${AppConstants.reviewsPath}/$appId');

  Future<List<ReviewModel>> fetchReviews(String appId) async {
    try {
      final snapshot = await _reviewsForApp(appId).get();
      if (!snapshot.exists || snapshot.value == null) return [];

      final raw = snapshot.value;
      if (raw is! Map) return [];

      final list = <ReviewModel>[];
      raw.forEach((key, value) {
        if (value is Map) {
          list.add(ReviewModel.fromMap(key.toString(), value));
        }
      });
      list.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      return list;
    } catch (e) {
      throw DataException('Failed to load reviews', e);
    }
  }

  Stream<List<ReviewModel>> watchReviews(String appId) {
    return _reviewsForApp(appId).onValue.map((event) {
      final snapshot = event.snapshot;
      if (!snapshot.exists || snapshot.value == null) return <ReviewModel>[];

      final raw = snapshot.value;
      if (raw is! Map) return <ReviewModel>[];

      final list = <ReviewModel>[];
      raw.forEach((key, value) {
        if (value is Map) {
          list.add(ReviewModel.fromMap(key.toString(), value));
        }
      });
      list.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      return list;
    });
  }

  /// One review per user per app: the review id is the user's uid, so
  /// posting again edits it. Afterwards the app's average rating is
  /// recomputed from what is actually stored and patched onto `apps/{id}/rating`.
  Future<void> submitReview({
    required String appId,
    required String userId,
    required String userName,
    required String msg,
    required int stars,
  }) async {
    if (stars < 1 || stars > 5) {
      throw const DataException('Rating must be between 1 and 5');
    }
    try {
      final review = ReviewModel(
        id: userId,
        appId: appId,
        userId: userId,
        userName: userName.isEmpty ? 'Anonymous' : userName,
        msg: msg.trim(),
        stars: stars,
        timestamp: DateTime.now().millisecondsSinceEpoch,
      );
      await _reviewsForApp(appId).child(userId).set(review.toMap());
    } catch (e) {
      throw DataException('Failed to submit review', e);
    }
    try {
      final all = await fetchReviews(appId);
      if (all.isNotEmpty) {
        final avg = all.map((r) => r.stars).reduce((a, b) => a + b) / all.length;
        await _db.ref('${AppConstants.appsPath}/$appId/rating').set(avg.toStringAsFixed(1));
      }
    } catch (_) {
      // Rating refresh is best-effort; the review itself is already saved.
    }
  }
}
