import '../datasources/supabase_app_datasource.dart';
import '../models/app_model.dart';

class AppRepository {
  final SupabaseAppDatasource _datasource;

  AppRepository({SupabaseAppDatasource? datasource})
      : _datasource = datasource ?? SupabaseAppDatasource();

  Future<List<AppModel>> getApps() => _datasource.fetchApps();

  Stream<List<AppModel>> watchApps() => _datasource.watchApps();

  Stream<List<AppModel>> watchApprovedApps() =>
      watchApps().map((apps) => apps.where((a) => a.isPublic).toList());

  Future<AppModel?> getAppById(String id) => _datasource.fetchAppById(id);

  Stream<AppModel?> watchAppById(String id) => _datasource.watchAppById(id);

  /// In-memory filtering helpers (call after loading).
  List<AppModel> filterFeatured(List<AppModel> apps) =>
      apps.where((a) => a.isFeatured).toList();

  List<AppModel> filterPopular(List<AppModel> apps) =>
      apps.where((a) => a.isPopular).toList();

  List<AppModel> filterRecent(List<AppModel> apps) =>
      apps.where((a) => a.isRecent).toList();

  List<AppModel> filterByCategory(List<AppModel> apps, String category) {
    if (category.isEmpty || category.toLowerCase() == 'all') return apps;
    return apps
        .where((a) => a.category.toLowerCase() == category.toLowerCase())
        .toList();
  }

  List<AppModel> search(List<AppModel> apps, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return apps;
    return apps.where((a) {
      return a.name.toLowerCase().contains(q) ||
          a.developer.toLowerCase().contains(q) ||
          a.packageName.toLowerCase().contains(q) ||
          a.category.toLowerCase().contains(q) ||
          a.description.toLowerCase().contains(q);
    }).toList();
  }

  List<String> extractCategories(List<AppModel> apps) {
    final set = <String>{};
    for (final a in apps) {
      if (a.category.isNotEmpty) set.add(a.category);
    }
    final list = set.toList()..sort();
    return list;
  }
}
