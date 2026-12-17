import 'package:edoo_klient/features/timetable/week_order.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('pořadí přednačítání: dva dopředu, jeden zpět', () {
    expect(weekPreloadOrder(), [0, 1, -1, 2, 3, -2, 4, 5, -3, 6, 7, -4, 8]);
  });

  test('pokračování do konce školního roku', () {
    final rest = extendToSchoolYearEnd(DateTime(2026, 12, 14), 8);
    expect(rest.first, 9);
    // týden obsahující 30. 6. 2027 začíná v pondělí 28. 6. 2027
    final lastMonday = DateTime(2026, 12, 14 + rest.last * 7);
    expect(lastMonday, DateTime(2027, 6, 28));
    expect(rest, List.generate(rest.length, (i) => 9 + i));
  });

  test('v létě (po 30. 6.) pokračuje do konce příštího školního roku', () {
    final rest = extendToSchoolYearEnd(DateTime(2027, 7, 5), 8);
    final lastMonday = DateTime(2027, 7, 5 + rest.last * 7);
    expect(lastMonday.year, 2028);
    expect(lastMonday.month, 6);
  });
}
