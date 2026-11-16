import '../datasources/supabase_review_datasource.dart';
import '../models/review_model.dart';

class ReviewRepository {
  final SupabaseReviewDatasource _datasource;

  ReviewRepository({SupabaseReviewDatasource? datasource})
      : _datasource = datasource ?? SupabaseReviewDatasource();

  Future<List<ReviewModel>> getReviews(String appId) =>
      _datasource.fetchReviews(appId);

  Stream<List<ReviewModel>> watchReviews(String appId) =>
      _datasource.watchReviews(appId);

  Future<void> submitReview({
    required String appId,
    required String userId,
    required String userName,
    required String msg,
    required int stars,
    bool installed = false,
  }) =>
      _datasource.submitReview(
        appId: appId,
        userId: userId,
        userName: userName,
        msg: msg,
        stars: stars,
        installed: installed,
      );

  Stream<Set<String>> watchMyVotes() => _datasource.watchMyVotes();
  Future<int> toggleHelpful(String reviewId) => _datasource.toggleHelpful(reviewId);
  Future<void> replyToReview(String reviewId, String reply) => _datasource.replyToReview(reviewId, reply);
  Future<void> reportReview(String reviewId, String reason) => _datasource.reportReview(reviewId, reason);
  Future<void> deleteMyReview(String reviewId) => _datasource.deleteMyReview(reviewId);
}
