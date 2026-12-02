import 'package:darkroot/core/catalog/blocklist.dart';
import 'package:darkroot/core/services/unlock_service.dart';
import 'package:darkroot/data/models/app_ads_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SourceBlocklist', () {
    test('a package is hidden from both sources unless one is named', () {
      final t = SourceBlocklist.tokens([
        {'pkg': 'com.bad.app'},
        {'pkg': 'org.only.fdroid', 'source': 'fdroid'},
        {'pkg': 'com.only.orion', 'source': 'orion'},
      ]);
      expect(SourceBlocklist.isBlocked(t, source: 'orion', pkg: 'com.bad.app', id: 'orion_x'), isTrue);
      expect(SourceBlocklist.isBlocked(t, source: 'fdroid', pkg: 'com.bad.app', id: 'fdroid_com.bad.app'), isTrue);
      expect(SourceBlocklist.isBlocked(t, source: 'fdroid', pkg: 'org.only.fdroid', id: 'fdroid_org.only.fdroid'), isTrue);
      expect(SourceBlocklist.isBlocked(t, source: 'orion', pkg: 'org.only.fdroid', id: 'orion_y'), isFalse);
      expect(SourceBlocklist.isBlocked(t, source: 'orion', pkg: 'com.only.orion', id: 'orion_z'), isTrue);
      expect(SourceBlocklist.isBlocked(t, source: 'fdroid', pkg: 'com.only.orion', id: 'fdroid_com.only.orion'), isFalse);
    });

    test('capital letters and spaces do not matter', () {
      final t = SourceBlocklist.tokens([
        {'pkg': '  Com.Bad.App ', 'source': 'ALL'}
      ]);
      expect(SourceBlocklist.isBlocked(t, source: 'orion', pkg: 'com.bad.APP', id: 'orion_1'), isTrue);
    });

    test('a store id hides exactly that app', () {
      final t = SourceBlocklist.tokens([
        {'pkg': 'fdroid_org.one'},
        {'pkg': 'orion_abc123'},
      ]);
      expect(SourceBlocklist.isBlocked(t, source: 'fdroid', pkg: '', id: 'fdroid_org.one'), isTrue);
      expect(SourceBlocklist.isBlocked(t, source: 'fdroid', pkg: 'org.two', id: 'fdroid_org.two'), isFalse);
      expect(SourceBlocklist.isBlocked(t, source: 'orion', pkg: 'whatever', id: 'orion_ABC123'), isTrue);
    });

    test('empty rows and an empty list hide nothing', () {
      expect(SourceBlocklist.tokens([{'pkg': ''}, {'name': 'x'}, 'text', null]), isEmpty);
      expect(SourceBlocklist.isBlocked(const {}, source: 'orion', pkg: 'a', id: 'orion_a'), isFalse);
      // an app without a package name is only ever hidden by its id
      final t = SourceBlocklist.tokens([{'pkg': 'com.x'}]);
      expect(SourceBlocklist.isBlocked(t, source: 'orion', pkg: '', id: 'orion_q'), isFalse);
    });

    test('changed() compares sets, not order', () {
      expect(SourceBlocklist.changed({'a', 'b'}, {'b', 'a'}), isFalse);
      expect(SourceBlocklist.changed({'a'}, {'a', 'b'}), isTrue);
    });
  });

  group('ads for other sources', () {
    const none = <String, AppAdsConfig>{};

    test('source of an id', () {
      expect(sourceOfId('orion_x'), 'orion');
      expect(sourceOfId('fdroid_org.y'), 'fdroid');
      expect(sourceOfId('abc123'), '');
    });

    test('switched OFF (default): Orion and F-Droid apps install freely', () {
      const g = AdsGlobalConfig();
      expect(effectiveAdsConfig('orion_x', none, g), isNull);
      expect(gateForConfig('orion_x', effectiveAdsConfig('orion_x', none, g), {}), Gate.open);
    });

    test('a source switched ON locks only that source, one ad per app', () {
      const g = AdsGlobalConfig(fdroidAds: true);
      final c = effectiveAdsConfig('fdroid_org.y', none, g);
      expect(c, isNotNull);
      expect(c!.appsPerReward, 1);
      expect(gateForConfig('fdroid_org.y', c, {}), Gate.locked);
      expect(gateForConfig('fdroid_org.y', c, {'fdroid_org.y'}), Gate.open);
      expect(effectiveAdsConfig('orion_x', none, g), isNull);
    });

    test('the global rewarded switch OFF opens everything again', () {
      const g = AdsGlobalConfig(enabled: false, orionAds: true, fdroidAds: true);
      expect(effectiveAdsConfig('orion_x', none, g), isNull);
    });

    test('DarkStore apps keep their own row, whatever the source switches say', () {
      const g = AdsGlobalConfig(orionAds: true, fdroidAds: true);
      expect(effectiveAdsConfig('store1', none, g), isNull);
      const own = {'store1': AppAdsConfig(adsEnabled: true, appsPerReward: 4)};
      expect(effectiveAdsConfig('store1', own, g)!.appsPerReward, 4);
      expect(gateFor('store1', own, {}), Gate.locked);
    });

    test('config parsing', () {
      final g = AdsGlobalConfig.fromMap({'orionAds': true, 'fdroidAds': 'true'});
      expect(g.orionAds, isTrue);
      expect(g.fdroidAds, isTrue);
      expect(AdsGlobalConfig.fromMap(const {}).orionAds, isFalse);
    });
  });
}
