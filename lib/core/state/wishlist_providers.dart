import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Free members can save this many apps for later; Premium is unlimited.
const int kFreeWishlistLimit = 10;

enum WishlistResult { added, removed, limitReached }

/// Apps saved for later ("heart" on a row), newest first, kept on the device.
class WishlistNotifier extends Notifier<List<String>> {
  static const _key = 'wishlist_ids_v1';

  @override
  List<String> build() {
    _load();
    return const <String>[];
  }

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final saved = p.getStringList(_key) ?? const <String>[];
      // anything saved before the load finished stays on top
      state = [...state, ...saved.where((e) => !state.contains(e))];
    } catch (_) {}
  }

  Future<void> _save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setStringList(_key, state);
    } catch (_) {}
  }

  bool has(String id) => state.contains(id);

  /// Takes one app off the list (no limit check needed). Returns where it was, for Undo.
  Future<int> remove(String id) async {
    final at = state.indexOf(id);
    if (at < 0) return -1;
    state = [for (final e in state) if (e != id) e];
    await _save();
    return at;
  }

  /// Puts an app back where it was (Undo of [remove]). Over the free limit it is still restored: it was theirs a second ago.
  Future<void> restore(String id, int at) async {
    if (state.contains(id)) return;
    final list = [...state];
    list.insert(at.clamp(0, list.length), id);
    state = list;
    await _save();
  }

  /// Takes many apps off at once (the "no longer available" ones, or everything).
  Future<void> removeAll(Iterable<String> ids) async {
    final drop = ids.toSet();
    if (drop.isEmpty) return;
    state = [for (final e in state) if (!drop.contains(e)) e];
    await _save();
  }

  Future<WishlistResult> toggle(String id, {required bool premium}) async {
    if (state.contains(id)) {
      state = [for (final e in state) if (e != id) e];
      await _save();
      return WishlistResult.removed;
    }
    if (!premium && state.length >= kFreeWishlistLimit) {
      return WishlistResult.limitReached;
    }
    state = [id, ...state];
    await _save();
    return WishlistResult.added;
  }
}

final wishlistProvider =
    NotifierProvider<WishlistNotifier, List<String>>(WishlistNotifier.new);
