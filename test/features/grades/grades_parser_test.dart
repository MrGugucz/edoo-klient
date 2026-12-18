import 'package:edoo_klient/features/grades/average.dart';
import 'package:edoo_klient/features/grades/grade_models.dart';
import 'package:edoo_klient/features/grades/grades_parser.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures.dart';

void main() {
  late List<SubjectGrades> subjects;
  late List<ListingEntry> listing;
  setUpAll(() {
    subjects = parseSubjects(fixture('evaluation_subjects.html'));
    listing = parseListing(fixture('evaluation_listing.html'));
  });

  SubjectGrades byCourse(String id) =>
      subjects.singleWhere((s) => s.courseId == id);

  test('všechny předměty včetně těch bez hodnocení', () {
    expect(subjects, hasLength(19));
    final pre = byCourse('12055');
    expect(pre.grades, isEmpty);
    expect(pre.shownAverage, isNull);
    expect(pre.code, 'PŘE 1');
  });

  test('ČJL: kód, název, učitel, období, průměr a známky', () {
    final c = byCourse('11791');
    expect(c.code, 'ČJL');
    expect(c.name, 'Český jazyk a literatura');
    expect(c.periodLabel, '1. pololetí 26/27');
    expect(c.shownAverage, 1.57);
    expect(c.scale.markFor(1.57), 2);
    expect(c.attendance, contains('1. pololetí 26/27: 75 %'));
    final half = c.grades.firstWhere((g) => g.raw == '2/3');
    expect(half.weight, 0.4);
    expect(half.value, 2.5);
    expect(half.topic, 'Klasicismus, osvícenství, preromantismus');
    final sum = c.grades.singleWhere((g) => g.summary);
    expect(sum.raw, '2');
    expect(sum.weight, isNull);
    expect(sum.counts, isFalse);
  });

  test('Nehodnoceno = bez hodnoty, nezapočítá se', () {
    final dot = byCourse('11975');
    final n = dot.grades.singleWhere((g) => g.raw == 'Nehodnoceno');
    expect(n.value, isNull);
    expect(n.excluded, isTrue);
    expect(n.topic, 'Sdělovací a záznamová technika');
  });

  test('„(dnes)“ ani „nez.“ nejsou součástí známky', () {
    final eko = byCourse('11978');
    expect(
      eko.grades.map((g) => g.raw),
      everyElement(matches(r'^(\d(/\d|[+-])?|N|Nehodnoceno)$')),
    );
  });

  test('AKCEPTAČNÍ: spočítaný průměr = průměr z webu u každého předmětu', () {
    final withAvg = subjects.where((s) => s.shownAverage != null).toList();
    expect(withAvg.length, greaterThanOrEqualTo(15));
    for (final s in withAvg) {
      expect(
        (subjectAverage(s)! - s.shownAverage!).abs(),
        lessThan(0.006),
        reason: '${s.code} (${s.courseId})',
      );
    }
  });

  test('vyřazení jedničky ČJL průměr změní', () {
    final c = byCourse('11791');
    final one = c.grades.firstWhere((g) => g.raw == '1' && g.counts);
    final avg = subjectAverage(c, excludedIds: {one.id})!;
    expect((avg - 1.57).abs(), greaterThan(0.006));
  });

  test('výpis: první položka, datum „Dnes“ z titulku, id hodnocení', () {
    final e = listing.first;
    expect(e.courseId, '11978');
    expect(e.grade.raw, '2');
    expect(e.grade.weight, 0.6);
    expect(e.grade.id, '909260');
    expect(e.grade.date, DateTime(2026, 12, 17));
    expect(e.grade.topic, 'Zásobování');
    expect(e.grade.teacher, 'Učitel A');
  });

  test('výpis: souhrnné položky bez váhy, datum z textu', () {
    final s = listing.where((e) => e.grade.summary).toList();
    expect(s, isNotEmpty);
    expect(s.every((e) => e.grade.weight == null), isTrue);
    final z = listing.singleWhere((e) => e.grade.id == '900565');
    expect(z.grade.summary, isTrue);
    expect(z.grade.date, DateTime(2026, 11, 17));
  });

  test('sloučení doplní datum, učitele a id podle předmětu a tématu', () {
    final merged = mergeListing(subjects, listing);
    final eko = merged.singleWhere((s) => s.courseId == '11978');
    final z = eko.grades.singleWhere((g) => g.topic == 'Zásobování');
    expect(z.id, '909260');
    expect(z.date, DateTime(2026, 12, 17));
    expect(z.teacher, 'Učitel A');
    // průměr se sloučením nemění
    expect(
      subjectAverage(eko),
      closeTo(subjectAverage(byCourse('11978'))!, 1e-9),
    );
    final withDate = merged
        .expand((s) => s.grades)
        .where((g) => g.date != null)
        .length;
    expect(withDate, greaterThan(40));
  });
}
