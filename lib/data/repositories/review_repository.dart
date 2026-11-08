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
  }) =>
      _datasource.submitReview(
        appId: appId,
        userId: userId,
        userName: userName,
        msg: msg,
        stars: stars,
      );
}
