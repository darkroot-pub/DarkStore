import 'package:flutter_test/flutter_test.dart';
import 'package:darkroot/data/models/app_model.dart';

void main() {
  test('AppModel.fromMap parses correctly', () {
    final app = AppModel.fromMap('1', {
      'name': 'Test App',
      'packageName': 'com.test',
      'rating': '4.5',
      'isApproved': true,
      'isSuspended': false,
      'screenshots': 'https://example.com/a.png,https://example.com/b.png',
    });
    expect(app.id, '1');
    expect(app.name, 'Test App');
    expect(app.rating, 4.5);
    expect(app.isApproved, true);
    expect(app.screenshots.length, 2);
    expect(app.isInstallable, false); // no apkUrl
  });
}
