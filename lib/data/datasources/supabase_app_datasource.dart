import '../models/app_model.dart';
import '../../core/errors/app_exception.dart';
import '../../core/utils/image_cache.dart';
import '../supabase/sb.dart';

/// Apps from Supabase. Reads the `apps_public` view, which already carries the
/// developer name read live from `users.dev_name`.
class SupabaseAppDatasource {
  SupabaseAppDatasource();

  static List<AppModel> _parse(Object raw, {required bool onlyPublic}) {
    final list = <AppModel>[];
    for (final r in (raw as List)) {
      final m = Map<String, dynamic>.from(r as Map);
      final app = AppModel.fromMap(Sb.s(m['id']), Sb.app(m));
      if (!onlyPublic || app.isPublic) list.add(app);
    }
    return list;
  }

  Future<Object> _fetchAll() async => await Sb.c.from('apps_public').select();

  /// Approved, non-suspended apps once.
  Future<List<AppModel>> fetchApps() async {
    try {
      return _parse(await _fetchAll(), onlyPublic: true);
    } catch (e) {
      throw DataException('Failed to load apps', e);
    }
  }

  /// Live list (Realtime) — the last answer is also cached on the phone so the
  /// catalogue appears instantly on the next start.
  Stream<List<AppModel>> watchApps() => Sb.live<List<AppModel>>(
        tables: const ['apps'],
        localTables: const ['users'], // developer name comes from users.dev_name
        fetch: _fetchAll,
        parse: (raw) => _parse(raw, onlyPublic: true),
        cacheKey: 'apps',
      ).map((list) {
        // icons are fetched into the disk cache ahead of time (no grey-box blink)
        ImageWarmer.warm(list.map((a) => a.logo));
        return list;
      });

  /// Every app the user may see, including their own pending/suspended ones.
  Stream<List<AppModel>> watchAllApps() => Sb.live<List<AppModel>>(
        tables: const ['apps'],
        localTables: const ['users'], // developer name comes from users.dev_name
        fetch: _fetchAll,
        parse: (raw) => _parse(raw, onlyPublic: false),
      );

  Future<AppModel?> fetchAppById(String id) async {
    try {
      final r = await Sb.c.from('apps_public').select().eq('id', id).limit(1);
      final l = _parse(r, onlyPublic: false);
      return l.isEmpty ? null : l.first;
    } catch (e) {
      throw DataException('Failed to load app $id', e);
    }
  }

  Stream<AppModel?> watchAppById(String id) => Sb.live<AppModel?>(
        tables: const ['apps'],
        localTables: const ['users'], // developer name comes from users.dev_name
        fetch: () async =>
            await Sb.c.from('apps_public').select().eq('id', id).limit(1),
        parse: (raw) {
          final l = _parse(raw, onlyPublic: false);
          return l.isEmpty ? null : l.first;
        },
      );
}
