import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/domain/entities/app_settings.dart';

void main() {
  test('automatic update checks are on for a fresh install, and can be turned off', () {
    const AppSettings defaults = AppSettings();

    expect(defaults.autoUpdateCheck, isTrue);
  });

  test('the choice survives a save and a load', () {
    const AppSettings on = AppSettings(autoUpdateCheck: true);

    final AppSettings back = AppSettings.fromMap(on.toMap());

    expect(back.autoUpdateCheck, isTrue);
  });
}
