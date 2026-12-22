import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'grade_models.dart';

/// Vlastní známky kalkulačky (jen v zařízení, server je nevidí).
class CustomGradesStore {
  CustomGradesStore(this._prefs);
  final SharedPreferences _prefs;
  static const _key = 'customGrades';

  Future<List<CustomGrade>> all() async {
    final s = _prefs.getString(_key);
    if (s == null) return [];
    try {
      return [
        for (final j in jsonDecode(s) as List)
          CustomGrade.fromJson((j as Map).cast<String, Object?>()),
      ];
    } on FormatException {
      return [];
    }
  }

  Future<List<CustomGrade>> forSubject(
    String courseId,
    String periodLabel,
  ) async => [
    for (final g in await all())
      if (g.courseId == courseId && g.periodLabel == periodLabel) g,
  ];

  Future<void> _save(List<CustomGrade> l) =>
      _prefs.setString(_key, jsonEncode([for (final g in l) g.toJson()]));

  Future<void> clear() => _prefs.remove(_key);

  Future<void> add(CustomGrade g) async => _save([...await all(), g]);

  Future<void> remove(String id) async => _save([
    for (final g in await all())
      if (g.id != id) g,
  ]);
}
