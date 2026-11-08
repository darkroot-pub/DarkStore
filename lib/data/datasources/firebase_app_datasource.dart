import 'package:firebase_database/firebase_database.dart';
import '../models/app_model.dart';
import '../../core/constants/app_constants.dart';
import '../../core/errors/app_exception.dart';

class FirebaseAppDatasource {
  final FirebaseDatabase _db;

  FirebaseAppDatasource({FirebaseDatabase? database})
      : _db = database ?? FirebaseDatabase.instance;

  DatabaseReference get _appsRef => _db.ref(AppConstants.appsPath);

  /// Fetch all approved, non-suspended apps once.
  Future<List<AppModel>> fetchApps() async {
    try {
      final snapshot = await _appsRef.get();
      if (!snapshot.exists || snapshot.value == null) return [];

      final raw = snapshot.value;
      if (raw is! Map) return [];

      final list = <AppModel>[];
      raw.forEach((key, value) {
        if (value is Map) {
          final app = AppModel.fromMap(key.toString(), value);
          if (app.isPublic) {
            list.add(app);
          }
        }
      });
      return list;
    } catch (e) {
      throw DataException('Failed to load apps', e);
    }
  }

  /// Stream of apps for reactive updates.
  Stream<List<AppModel>> watchApps() {
    return _appsRef.onValue.map((event) {
      final snapshot = event.snapshot;
      if (!snapshot.exists || snapshot.value == null) return <AppModel>[];

      final raw = snapshot.value;
      if (raw is! Map) return <AppModel>[];

      final list = <AppModel>[];
      raw.forEach((key, value) {
        if (value is Map) {
          final app = AppModel.fromMap(key.toString(), value);
          if (app.isPublic) {
            list.add(app);
          }
        }
      });
      return list;
    }).handleError((e) {
      throw DataException('Apps stream error', e);
    });
  }

  /// Every app record, including pending/suspended ones (developers need to
  /// see their own suspended apps and why). Filter in the caller.
  Stream<List<AppModel>> watchAllApps() {
    return _appsRef.onValue.map((event) {
      final snapshot = event.snapshot;
      if (!snapshot.exists || snapshot.value == null) return <AppModel>[];
      final raw = snapshot.value;
      if (raw is! Map) return <AppModel>[];
      final list = <AppModel>[];
      raw.forEach((key, value) {
        if (value is Map) {
          list.add(AppModel.fromMap(key.toString(), value));
        }
      });
      return list;
    });
  }

  Future<AppModel?> fetchAppById(String id) async {
    try {
      final snapshot = await _appsRef.child(id).get();
      if (!snapshot.exists || snapshot.value == null) return null;
      final value = snapshot.value;
      if (value is! Map) return null;
      return AppModel.fromMap(id, value);
    } catch (e) {
      throw DataException('Failed to load app $id', e);
    }
  }

  Stream<AppModel?> watchAppById(String id) {
    return _appsRef.child(id).onValue.map((event) {
      final snapshot = event.snapshot;
      if (!snapshot.exists || snapshot.value == null) return null;
      final value = snapshot.value;
      if (value is! Map) return null;
      return AppModel.fromMap(id, value);
    });
  }
}
