import 'package:edoo_klient/features/grades/custom_grades_store.dart';
import 'package:edoo_klient/features/grades/grade_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

CustomGrade c(String id, String course, String period, double v) => CustomGrade(
  id: id,
  courseId: course,
  periodLabel: period,
  value: v,
  weight: 0.6,
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('přidání, filtrování podle předmětu a období, odebrání', () async {
    final prefs = await SharedPreferences.getInstance();
    final s = CustomGradesStore(prefs);
    await s.add(c('a', '1', 'P1', 4));
    await s.add(c('b', '1', 'P2', 3));
    await s.add(c('c', '2', 'P1', 1));
    expect((await s.forSubject('1', 'P1')).map((g) => g.id), ['a']);
    expect((await s.all()).length, 3);
    await s.remove('a');
    expect(await s.forSubject('1', 'P1'), isEmpty);
  });

  test('vlastní známky přežijí nové otevření úložiště (restart)', () async {
    final prefs = await SharedPreferences.getInstance();
    await CustomGradesStore(prefs).add(c('a', '1', 'P1', 2.5));
    final again = await CustomGradesStore(prefs).forSubject('1', 'P1');
    expect(again.single.value, 2.5);
    expect(again.single.weight, 0.6);
  });
}
