import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppThemeMode { system, light, dark }

class AppSettings {
  const AppSettings({
    this.themeMode = AppThemeMode.system,
    this.schoolHost = defaultSchoolHost,
    this.preloadOnCellular = true,
  });

  static const defaultSchoolHost = 'sos-nmor.edookit.net';

  final AppThemeMode themeMode;
  final String schoolHost;
  final bool preloadOnCellular;

  AppSettings copyWith({
    AppThemeMode? themeMode,
    String? schoolHost,
    bool? preloadOnCellular,
  }) =>
      AppSettings(
        themeMode: themeMode ?? this.themeMode,
        schoolHost: schoolHost ?? this.schoolHost,
        preloadOnCellular: preloadOnCellular ?? this.preloadOnCellular,
      );
}

class SettingsStore {
  SettingsStore(this._prefs);
  final SharedPreferences _prefs;

  static const _kTheme = 'theme_mode';
  static const _kHost = 'school_host';
  static const _kCellular = 'preload_on_cellular';

  AppSettings load() {
    final themeName = _prefs.getString(_kTheme);
    return AppSettings(
      themeMode: AppThemeMode.values.firstWhere(
        (m) => m.name == themeName,
        orElse: () => AppThemeMode.system,
      ),
      schoolHost: _prefs.getString(_kHost) ?? AppSettings.defaultSchoolHost,
      preloadOnCellular: _prefs.getBool(_kCellular) ?? true,
    );
  }

  Future<void> save(AppSettings s) async {
    await _prefs.setString(_kTheme, s.themeMode.name);
    await _prefs.setString(_kHost, s.schoolHost);
    await _prefs.setBool(_kCellular, s.preloadOnCellular);
  }
}

/// Přepisuje se v main() hodnotou načtenou při startu.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('sharedPreferencesProvider není přepsán'),
);

class SettingsNotifier extends Notifier<AppSettings> {
  late SettingsStore _store;

  @override
  AppSettings build() {
    _store = SettingsStore(ref.watch(sharedPreferencesProvider));
    return _store.load();
  }

  Future<void> update(AppSettings s) async {
    state = s;
    await _store.save(s);
  }
}

final settingsProvider =
    NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);
