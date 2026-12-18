import 'package:flutter_test/flutter_test.dart';
import 'package:joetube/domain/entities/app_settings.dart';

void main() {
  test('automatic update checks are off unless the user turns them on', () {
    const AppSettings defaults = AppSettings();

    expect(defaults.autoUpdateCheck, isFalse);
  });

  test('the choice survives a save and a load', () {
    const AppSettings on = AppSettings(autoUpdateCheck: true);

    final AppSettings back = AppSettings.fromMap(on.toMap());

    expect(back.autoUpdateCheck, isTrue);
  });
}
