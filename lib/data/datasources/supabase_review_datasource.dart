import '../models/review_model.dart';
import '../../core/errors/app_exception.dart';
import '../supabase/sb.dart';

class SupabaseReviewDatasource {
  SupabaseReviewDatasource();

  static List<ReviewModel> _parse(Object raw) {
    final list = <ReviewModel>[];
    for (final r in (raw as List)) {
      final m = Map<String, dynamic>.from(r as Map);
      list.add(ReviewModel.fromMap(Sb.s(m['id']), {
        'appId': Sb.s(m['app_id']),
        'userId': Sb.s(m['user_id']),
        'userName': Sb.s(m['user_name']),
        'msg': Sb.s(m['msg']),
        'stars': m['stars'] ?? 5,
        'timestamp': Sb.ms(m['created_at']),
      }));
    }
    list.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return list;
  }

  Future<Object> _fetch(String appId) async => await Sb.c
      .from('reviews')
      .select()
      .eq('app_id', appId)
      .order('created_at', ascending: false);

  Future<List<ReviewModel>> fetchReviews(String appId) async {
    try {
      return _parse(await _fetch(appId));
    } catch (e) {
      throw DataException('Failed to load reviews', e);
    }
  }

  Stream<List<ReviewModel>> watchReviews(String appId) => Sb.live<List<ReviewModel>>(
        tables: const ['reviews'],
        fetch: () => _fetch(appId),
        parse: _parse,
      );

  /// One review per user per app (posting again edits it). The app's average
  /// rating is recalculated by a database trigger.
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
      await Sb.c.from('reviews').upsert({
        'id': '${appId}__$userId',
        'app_id': appId,
        'user_id': userId,
        'user_name': userName.isEmpty ? 'Anonymous' : userName,
        'msg': msg.trim(),
        'stars': stars,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'app_id,user_id');
      Sb.notify('reviews');
    } catch (e) {
      throw DataException('Failed to submit review', e);
    }
  }
}
