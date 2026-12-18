import 'package:edoo_klient/core/theme.dart';
import 'package:edoo_klient/features/grades/grade_models.dart';
import 'package:edoo_klient/features/grades/grades_parser.dart';
import 'package:edoo_klient/features/grades/subject_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fixtures.dart';

void main() {
  late SubjectGrades cjl;
  setUpAll(() {
    cjl = parseSubjects(fixture('evaluation_subjects.html'))
        .singleWhere((s) => s.courseId == '11791');
  });

  Widget host(Widget child) => MaterialApp(
    theme: buildTheme(Brightness.light),
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );

  testWidgets('bez úprav ukazuje průměr z webu', (t) async {
    await t.pumpWidget(host(SubjectCard(subject: cjl)));
    expect(find.text('1,57'), findsWidgets);
    expect(find.textContaining('→'), findsNothing);
  });

  testWidgets('vlastní 4 s váhou 0,6 → „1,57 → 2,45“', (t) async {
    await t.pumpWidget(
      host(
        SubjectCard(
          subject: cjl,
          custom: const [
            CustomGrade(
              id: 'x',
              courseId: '11791',
              periodLabel: '1. pololetí 26/27',
              value: 4,
              weight: 0.6,
            ),
          ],
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('1,57 → 2,45'), findsOneWidget);
  });

  testWidgets('klepnutí na skutečnou známku ji vyřadí a průměr přepočítá', (
    t,
  ) async {
    await t.pumpWidget(host(SubjectCard(subject: cjl)));
    await t.tap(find.text('2/3').first);
    await t.pumpAndSettle();
    expect(find.text('1,57 → 1,00'), findsOneWidget);
    // druhé klepnutí vrátí
    await t.tap(find.text('2/3').first);
    await t.pumpAndSettle();
    expect(find.textContaining('→'), findsNothing);
  });
}
