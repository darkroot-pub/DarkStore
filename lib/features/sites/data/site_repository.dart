import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../data/supabase/sb.dart';
import 'site_model.dart';

/// How the list is ordered.
enum SiteSort { popular, newest }

/// Everything the app does with the `sites`, `site_likes` and `site_reports` tables.
/// Rules (https only, limits, suspended = hidden) are enforced by the database; this only talks to it.
class SiteRepository {
  SiteRepository._();

  static const _cols =
      'id,owner_uid,title,url,description,category,thumbnail,status,suspension_reason,like_count,view_count,open_count,created_at';

  static List<SiteModel> _rows(dynamic raw) =>
      [for (final r in raw as List) SiteModel.fromRow(Map<String, dynamic>.from(r as Map))];

  /// Live websites. [category] "All" = every category; [query] searches title and description.
  static Future<List<SiteModel>> list({
    SiteSort sort = SiteSort.popular,
    String category = 'All',
    String query = '',
    int limit = 60,
  }) async {
    var q = Sb.c.from('sites').select(_cols).eq('status', 'live');
    if (category != 'All') q = q.eq('category', category);
    final term = query.trim().replaceAll(RegExp(r'[%,()*\\]'), ' ').trim();
    if (term.isNotEmpty) q = q.or('title.ilike.%$term%,description.ilike.%$term%');
    final ordered = sort == SiteSort.popular
        ? q.order('like_count', ascending: false).order('created_at', ascending: false)
        : q.order('created_at', ascending: false);
    return _rows(await ordered.limit(limit));
  }

  /// One website (also a suspended one when it is yours).
  static Future<SiteModel?> byId(String id) async {
    final r = await Sb.c.from('sites').select(_cols).eq('id', id).limit(1);
    final l = _rows(r);
    return l.isEmpty ? null : l.first;
  }

  /// The websites I shared, including suspended ones.
  static Future<List<SiteModel>> mine(String uid) async =>
      _rows(await Sb.c.from('sites').select(_cols).eq('owner_uid', uid).order('created_at', ascending: false));

  /// Ids of the websites I liked (row level security returns only my own rows).
  static Future<Set<String>> likedIds() async {
    final r = await Sb.c.from('site_likes').select('site_id');
    return {for (final x in r as List) '${(x as Map)['site_id']}'};
  }

  static Future<void> like(String siteId, String uid) =>
      Sb.c.from('site_likes').insert({'site_id': siteId, 'user_uid': uid});

  static Future<void> unlike(String siteId, String uid) =>
      Sb.c.from('site_likes').delete().eq('site_id', siteId).eq('user_uid', uid);

  static Future<void> report(String siteId, String uid, String reason) =>
      Sb.c.from('site_reports').upsert({'site_id': siteId, 'reporter_uid': uid, 'reason': reason}, onConflict: 'site_id,reporter_uid');

  /// Counters. Fire and forget: a failure must never get in the way of what the person is doing.
  static void countView(String id) => _quiet('site_view', id);
  static void countOpen(String id) => _quiet('site_open', id);
  static void _quiet(String fn, String id) {
    () async {
      try {
        await Sb.c.rpc(fn, params: {'p_id': id});
      } catch (_) {}
    }();
  }

  static Future<void> create({
    required String uid,
    required String title,
    required String url,
    required String description,
    required String category,
    required String thumbnail,
  }) =>
      Sb.c.from('sites').insert({
        'owner_uid': uid,
        'title': title,
        'url': url,
        'description': description,
        'category': category,
        'thumbnail': thumbnail,
      });

  static Future<void> update(
    String id, {
    required String title,
    required String url,
    required String description,
    required String category,
    required String thumbnail,
  }) =>
      Sb.c.from('sites').update({
        'title': title,
        'url': url,
        'description': description,
        'category': category,
        'thumbnail': thumbnail,
      }).eq('id', id);

  static Future<void> delete(String id) => Sb.c.from('sites').delete().eq('id', id);

  /// A sentence a person can act on, instead of a database error.
  static String friendlyError(Object e) {
    if (e is PostgrestException) {
      if (e.code == '23505') return 'You already shared this link.';
      if (e.code == '23514') return 'Please check the link and the text lengths, then try again.';
      if (e.code == '42501') return 'You cannot do this right now. Please sign in again or try later.';
      if (e.code == 'P0001' && e.message.isNotEmpty) return e.message;
    }
    return 'Could not reach DarkStore. Check your connection and try again.';
  }
}
