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
        'helpfulCount': m['helpful_count'] ?? 0,
        'installed': m['installed'] == true,
        'devReply': Sb.s(m['dev_reply']),
        'devReplyAt': Sb.ms(m['dev_reply_at']),
        'hidden': m['hidden'] == true,
      }));
    }
    // moderation-hidden reviews are only shown to their writer
    final me = Sb.uid;
    list.removeWhere((r) => r.hidden && r.userId != me);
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
    bool installed = false,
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
        'installed': installed,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'app_id,user_id');
      Sb.notify('reviews');
    } catch (e) {
      throw DataException('Failed to submit review', e);
    }
  }

  /// Ids of the reviews the signed-in user marked helpful.
  Stream<Set<String>> watchMyVotes() => Sb.live<Set<String>>(
        tables: const ['review_votes'],
        fetch: () async => await Sb.c.from('review_votes').select('review_id').eq('user_id', Sb.uid),
        parse: (raw) => {for (final r in (raw as List)) Sb.s((r as Map)['review_id'])},
      );

  /// Marks / unmarks a review as helpful. Returns the new count.
  Future<int> toggleHelpful(String reviewId) async {
    try {
      final r = await Sb.c.rpc('toggle_review_helpful', params: {'p_review_id': reviewId});
      Sb.notify('review_votes');
      Sb.notify('reviews');
      if (r is Map && r['count'] is num) return (r['count'] as num).toInt();
      return 0;
    } catch (e) {
      throw DataException('Could not save your vote', e);
    }
  }

  /// The app's developer answers a review in public. An empty text removes the reply.
  Future<void> replyToReview(String reviewId, String reply) async {
    try {
      await Sb.c.rpc('reply_to_review', params: {'p_review_id': reviewId, 'p_reply': reply.trim()});
      Sb.notify('reviews');
    } catch (e) {
      throw DataException('Could not save the reply', e);
    }
  }

  /// Flags a review for the admin. Enough reports hide it automatically.
  Future<void> reportReview(String reviewId, String reason) async {
    try {
      await Sb.c.rpc('report_review', params: {'p_review_id': reviewId, 'p_reason': reason});
      Sb.notify('reviews');
    } catch (e) {
      throw DataException('Could not send the report', e);
    }
  }

  /// Removes the signed-in user's own review (the app rating is recalculated by the database).
  Future<void> deleteMyReview(String reviewId) async {
    try {
      await Sb.c.from('reviews').delete().eq('id', reviewId).eq('user_id', Sb.uid);
      Sb.notify('reviews');
    } catch (e) {
      throw DataException('Could not delete the review', e);
    }
  }
}
