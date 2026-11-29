import 'package:darkroot/core/services/unlock_service.dart';
import 'package:darkroot/data/models/app_ads_config.dart';
import 'package:flutter_test/flutter_test.dart';

/// Same cases as the backend test (tests/test_ads_rewards.py -> unlock_valid), so the app and the server agree.
void main() {
  final unlockedAt = DateTime.utc(2026, 5, 1);
  final row = UnlockRow('a', unlockedAt: unlockedAt, versionCode: 3);

  group('unlockWhy / unlockStillValid', () {
    test('no rule switched on: an unlock counts, whatever the app version is', () {
      expect(unlockWhy(row, const AppAdsConfig(adsEnabled: true), 99), UnlockWhy.none);
      expect(unlockStillValid(row, const AppAdsConfig(adsEnabled: true), 99), isTrue);
    });

    test('ask again after update: same version counts, a newer version does not', () {
      const c = AppAdsConfig(adsEnabled: true, relockOnUpdate: true);
      expect(unlockWhy(row, c, 3), UnlockWhy.none);
      expect(unlockWhy(row, c, 2), UnlockWhy.none);
      expect(unlockWhy(row, c, 4), UnlockWhy.newVersion);
      expect(unlockStillValid(row, c, 4), isFalse);
    });

    test('the switch off means a new version never asks again', () {
      expect(unlockWhy(row, const AppAdsConfig(adsEnabled: true, relockOnUpdate: false), 4), UnlockWhy.none);
    });

    test('app list not loaded yet (version unknown): the unlock is kept, the server decides at install time', () {
      expect(unlockWhy(row, const AppAdsConfig(adsEnabled: true, relockOnUpdate: true), null), UnlockWhy.none);
    });

    test('reset for everyone: only unlocks made before the reset stop counting', () {
      expect(unlockWhy(row, AppAdsConfig(adsEnabled: true, resetAt: DateTime.utc(2026, 6, 1)), 3), UnlockWhy.reset);
      expect(unlockWhy(row, AppAdsConfig(adsEnabled: true, resetAt: DateTime.utc(2026, 4, 1)), 3), UnlockWhy.none);
      expect(unlockWhy(row, AppAdsConfig(adsEnabled: true, resetAt: unlockedAt), 3), UnlockWhy.none); // same instant counts
    });

    test('a row without a time is not trusted once a reset exists', () {
      expect(unlockWhy(const UnlockRow('a'), AppAdsConfig(adsEnabled: true, resetAt: DateTime.utc(2026, 4, 1)), 1), UnlockWhy.reset);
    });

    test('no row / no config: nothing to explain, and no row is never valid', () {
      expect(unlockWhy(null, const AppAdsConfig(), 1), UnlockWhy.none);
      expect(unlockWhy(row, null, 1), UnlockWhy.none);
      expect(unlockStillValid(null, const AppAdsConfig(), 1), isFalse);
    });

    test('reset wins when both apply', () {
      final c = AppAdsConfig(adsEnabled: true, relockOnUpdate: true, resetAt: DateTime.utc(2026, 6, 1));
      expect(unlockWhy(row, c, 9), UnlockWhy.reset);
    });
  });

  group('parsing', () {
    test('AppAdsConfig reads relockOnUpdate and resetAt, and is fine without them (SQL not run yet)', () {
      final c = AppAdsConfig.fromMap({'adsEnabled': true, 'relockOnUpdate': true, 'resetAt': '2026-11-30T05:17:00+00:00'});
      expect(c.relockOnUpdate, isTrue);
      expect(c.resetAt, DateTime.utc(2026, 11, 30, 5, 17));
      final d = AppAdsConfig.fromMap({'adsEnabled': true});
      expect(d.relockOnUpdate, isFalse);
      expect(d.resetAt, isNull);
      expect(AppAdsConfig.fromMap({'resetAt': null}).resetAt, isNull);
      expect(AppAdsConfig.fromMap({'resetAt': 'garbage'}).resetAt, isNull);
    });

    test('UnlockRow.fromMap copes with missing columns', () {
      final r = UnlockRow.fromMap({'app_id': 'x', 'unlocked_at': '2026-10-27T12:38:25.729+00:00'});
      expect(r.appId, 'x');
      expect(r.versionCode, 0);
      expect(r.unlockedAt, DateTime.utc(2026, 10, 27, 12, 38, 25, 729));
      expect(UnlockRow.fromMap({'app_id': 'y', 'unlocked_version_code': 7}).versionCode, 7);
    });

    test('AppVersions compares by value', () {
      expect(const AppVersions({'a': 1, 'b': 2}) == const AppVersions({'a': 1, 'b': 2}), isTrue);
      expect(const AppVersions({'a': 1}) == const AppVersions({'a': 2}), isFalse);
      expect(const AppVersions({'a': 1}).hashCode, const AppVersions({'a': 1}).hashCode);
    });
  });
}
