import 'package:edoo_klient/features/grades/average.dart';
import 'package:edoo_klient/features/grades/grade_models.dart';
import 'package:flutter_test/flutter_test.dart';

Grade g(
  String raw,
  double? w, {
  bool summary = false,
  bool excluded = false,
  String? id,
}) => Grade(
  id: id ?? '$raw$w',
  raw: raw,
  value: parseGradeValue(raw),
  weight: w,
  summary: summary,
  excluded: excluded,
);

SubjectGrades subj(List<Grade> grades) => SubjectGrades(
  courseId: '1',
  code: 'ČJL',
  name: 'Český jazyk',
  periodLabel: '1. pololetí 26/27',
  scale: GradeScale.standard,
  grades: grades,
);

void main() {
  test('převod hodnot známek', () {
    expect(parseGradeValue('1'), 1);
    expect(parseGradeValue('2/3'), 2.5);
    expect(parseGradeValue('1/2'), 1.5);
    expect(parseGradeValue('Nehodnoceno'), isNull);
    expect(parseGradeValue('N'), isNull);
    expect(parseGradeValue(''), isNull);
  });

  test('známky s mínusem a plusem: 1- = 1,25, 2+ = 1,75', () {
    expect(parseGradeValue('1-'), 1.25);
    expect(parseGradeValue('2+'), 1.75);
    expect(parseGradeValue('3-'), 3.25);
    expect(parseGradeValue(' 4+ '), 3.75);
  });

  test('popisek známky pro hodnotu (jako na webu)', () {
    expect(gradeLabel(1), '1');
    expect(gradeLabel(1.25), '1-');
    expect(gradeLabel(1.5), '1/2');
    expect(gradeLabel(1.75), '2+');
    expect(gradeLabel(5), '5');
  });

  test('vážený průměr ČJL = 1,57 jako v Edookitu', () {
    final s = subj([
      g('1', 0.05),
      g('1', 0.1),
      g('2/3', 0.4),
      g('1', 0.4),
      g('1', 0.1),
      g('2', null, summary: true),
    ]);
    expect(subjectAverage(s)!, closeTo(1.571, 0.001));
  });

  test('předmět jen s N nebo souhrnnou známkou nemá průměr', () {
    final s = subj([g('N', 0.6), g('2', null, summary: true)]);
    expect(subjectAverage(s), isNull);
  });

  test('vlastní známka se započítá i bez skutečných', () {
    final s = subj([g('N', 0.6)]);
    expect(
      subjectAverage(
        s,
        custom: [
          CustomGrade(
            id: 'c',
            courseId: '1',
            periodLabel: '1. pololetí 26/27',
            value: 2,
            weight: 1,
          ),
        ],
      ),
      2.0,
    );
  });

  test('vyřazená známka (co kdyby) se nezapočítá', () {
    final s = subj([g('1', 0.4, id: 'a'), g('3', 0.4, id: 'b')]);
    expect(subjectAverage(s), 2.0);
    expect(subjectAverage(s, excludedIds: {'b'}), 1.0);
  });

  test('známka označená nez. se nepočítá', () {
    final s = subj([g('1', 0.4), g('5', 0.4, excluded: true)]);
    expect(subjectAverage(s), 1.0);
  });

  test('stupnice z titulku budíku', () {
    final sc = GradeScale.parse(
      '5: Hůře než 4.5, 4: Lépe než 4.5, 3: Lépe než 3.5, 2: Lépe než 2.5, 1: Lépe než 1.5',
    );
    expect(sc.markFor(1.57), 2);
    expect(sc.markFor(1.49), 1);
    expect(sc.markFor(4.6), 5);
  });
}
