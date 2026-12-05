import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/utils/providers.dart';
import '../data/site_model.dart';
import '../data/site_repository.dart';

final siteSortProvider = StateProvider<SiteSort>((ref) => SiteSort.popular);
final siteCategoryProvider = StateProvider<String>((ref) => 'All');
final siteQueryProvider = StateProvider<String>((ref) => '');

/// The Websites list for the current search / category / order.
final sitesListProvider = FutureProvider.autoDispose<List<SiteModel>>((ref) {
  final sort = ref.watch(siteSortProvider);
  final cat = ref.watch(siteCategoryProvider);
  final q = ref.watch(siteQueryProvider);
  return SiteRepository.list(sort: sort, category: cat, query: q);
});

/// The websites I shared (including suspended ones, with the reason).
final mySitesProvider = FutureProvider.autoDispose<List<SiteModel>>((ref) {
  final user = ref.watch(currentUserProvider);
  if (user == null || user.isAnonymous) return const <SiteModel>[];
  return SiteRepository.mine(user.uid);
});

/// One website by id (deep links and the page opened from a notification).
final siteByIdProvider = FutureProvider.autoDispose.family<SiteModel?, String>((ref, id) => SiteRepository.byId(id));

/// Which websites I liked, plus the +1 / -1 I added on this screen so the number moves at once.
class SiteLikes {
  final Set<String> liked;
  final Map<String, int> delta;
  const SiteLikes({this.liked = const {}, this.delta = const {}});

  int countFor(SiteModel s) => (s.likeCount + (delta[s.id] ?? 0)).clamp(0, 1 << 30).toInt();
}

class SiteLikesNotifier extends StateNotifier<SiteLikes> {
  SiteLikesNotifier(this._uid) : super(const SiteLikes()) {
    _load();
  }
  final String? _uid;

  Future<void> _load() async {
    if (_uid == null) return;
    try {
      final ids = await SiteRepository.likedIds();
      if (mounted) state = SiteLikes(liked: ids, delta: state.delta);
    } catch (_) {}
  }

  /// A fresh list was loaded: the numbers in it already include my earlier likes.
  void listReloaded() => state = SiteLikes(liked: state.liked);

  /// Returns an error sentence, or null when it worked.
  Future<String?> toggle(String siteId) async {
    final uid = _uid;
    if (uid == null) return 'Please sign in to like websites.';
    final was = state.liked.contains(siteId);
    final liked = {...state.liked};
    final delta = {...state.delta};
    if (was) {
      liked.remove(siteId);
      delta[siteId] = (delta[siteId] ?? 0) - 1;
    } else {
      liked.add(siteId);
      delta[siteId] = (delta[siteId] ?? 0) + 1;
    }
    final before = state;
    state = SiteLikes(liked: liked, delta: delta);
    try {
      if (was) {
        await SiteRepository.unlike(siteId, uid);
      } else {
        await SiteRepository.like(siteId, uid);
      }
      return null;
    } catch (e) {
      if (mounted) state = before;
      return SiteRepository.friendlyError(e);
    }
  }
}

final siteLikesProvider = StateNotifierProvider<SiteLikesNotifier, SiteLikes>((ref) {
  final user = ref.watch(currentUserProvider);
  return SiteLikesNotifier(user == null || user.isAnonymous ? null : user.uid);
});
