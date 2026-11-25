import 'package:flutter_test/flutter_test.dart';

import 'package:darkroot/data/models/app_config_models.dart';

void main() {
  final t0 = DateTime(2026, 11, 25, 12, 0);
  int ms(DateTime d) => d.millisecondsSinceEpoch;

  group('MaintenanceConfig', () {
    test('old rows keep working: enabled without times blocks until switched off', () {
      final on = MaintenanceConfig.fromMap({'enabled': true});
      expect(on.activeAt(t0), isTrue);
      expect(on.nextChange(t0), isNull);
      expect(MaintenanceConfig.fromMap({'isEnabled': 'true'}).activeAt(t0), isTrue);
      expect(MaintenanceConfig.fromMap(const {}).activeAt(t0), isFalse);
      expect(MaintenanceConfig.fromMap({'enabled': false, 'startAt': ms(t0.subtract(const Duration(hours: 1)))}).activeAt(t0), isFalse);
    });

    test('a start in the future keeps the store open until then', () {
      final c = MaintenanceConfig.fromMap({'enabled': true, 'startAt': ms(t0.add(const Duration(hours: 2)))});
      expect(c.activeAt(t0), isFalse);
      expect(c.activeAt(t0.add(const Duration(hours: 2))), isTrue);
      expect(c.activeAt(t0.add(const Duration(hours: 5))), isTrue); // no end: stays on
    });

    test('an end time opens the store again by itself', () {
      final c = MaintenanceConfig.fromMap({
        'enabled': true,
        'startAt': ms(t0.subtract(const Duration(hours: 1))),
        'endAt': ms(t0.add(const Duration(minutes: 30))),
      });
      expect(c.activeAt(t0), isTrue);
      expect(c.activeAt(t0.add(const Duration(minutes: 30))), isFalse);
      expect(c.activeAt(t0.add(const Duration(minutes: 31))), isFalse);
    });

    test('heads-up appears only inside the warning window before a start', () {
      final start = t0.add(const Duration(minutes: 40));
      final c = MaintenanceConfig.fromMap({'enabled': true, 'startAt': ms(start), 'warnMinutes': 60});
      expect(c.headsUpAt(t0), isTrue);
      expect(c.headsUpAt(t0.subtract(const Duration(minutes: 30))), isFalse); // 70 min before
      expect(c.headsUpAt(start), isFalse); // already started
      expect(MaintenanceConfig.fromMap({'enabled': true, 'startAt': ms(start), 'warnMinutes': 0}).headsUpAt(t0), isFalse);
      expect(MaintenanceConfig.fromMap({'enabled': false, 'startAt': ms(start)}).headsUpAt(t0), isFalse);
    });

    test('nextChange picks the nearest moment: warning, start, then end', () {
      final start = t0.add(const Duration(hours: 3));
      final end = t0.add(const Duration(hours: 4));
      final c = MaintenanceConfig.fromMap({'enabled': true, 'startAt': ms(start), 'endAt': ms(end), 'warnMinutes': 30});
      expect(c.nextChange(t0), start.subtract(const Duration(minutes: 30)));
      expect(c.nextChange(start.subtract(const Duration(minutes: 10))), start);
      expect(c.nextChange(start.add(const Duration(minutes: 1))), end);
      expect(c.nextChange(end), isNull);
      expect(MaintenanceConfig.fromMap({'enabled': false, 'startAt': ms(start)}).nextChange(t0), isNull);
    });

    test('blank text falls back, warnMinutes is limited to a day', () {
      final c = MaintenanceConfig.fromMap({'enabled': true, 'title': ' ', 'message': '', 'warnMinutes': 99999});
      expect(c.title, 'Under maintenance');
      expect(c.message, MaintenanceConfig.defaultMessage);
      expect(c.warnMinutes, 1440);
    });
  });
}
