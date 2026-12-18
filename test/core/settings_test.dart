import 'package:edoo_klient/core/settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('výchozí nastavení na prázdném úložišti', () async {
    final store = SettingsStore(await SharedPreferences.getInstance());
    final s = store.load();
    expect(s.themeMode, AppThemeMode.system);
    expect(s.schoolHost, 'sos-nmor.edookit.net');
    expect(s.preloadOnCellular, isTrue);
  });

  test('uložené nastavení přežije nové načtení', () async {
    final prefs = await SharedPreferences.getInstance();
    await SettingsStore(prefs).save(
      const AppSettings(
        themeMode: AppThemeMode.dark,
        schoolHost: 'x.edookit.net',
        preloadOnCellular: false,
      ),
    );
    final s = SettingsStore(prefs).load();
    expect(s.themeMode, AppThemeMode.dark);
    expect(s.schoolHost, 'x.edookit.net');
    expect(s.preloadOnCellular, isFalse);
  });
}
