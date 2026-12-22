import 'dart:convert';

import 'package:edoo_klient/core/theme.dart';
import 'package:edoo_klient/features/detail/detail_models.dart';
import 'package:edoo_klient/features/detail/detail_parser.dart';
import 'package:edoo_klient/features/detail/detail_view.dart';
import 'package:edoo_klient/features/detail/rich_text.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fixtures.dart';

void main() {
  group('parser detailu', () {
    test('zpráva', () {
      final d = parseDetail(fixture('synthetic/detail_message.html'));
      expect(d.heading, 'Detail zprávy');
      expect(d.title, 'Výlet do hor');
      expect(d.rows.map((r) => r.label), [
        'Text zprávy',
        'Odesílatel',
        'Předmět',
        'Odeslané',
      ]);
      expect(d.rows[0].html, contains('<strong>pevné boty</strong>'));
      expect(d.rows[1].text, 'Mgr. Alena Vzorová');
      expect(d.rows[2].text, 'ZEM - Zeměpis ZEM - 1.X');
      expect(d.rows[2].href, '/courses/detail?courseId=1');
      expect(d.rows[3].text, 'Po 23. 11. 2026, 10:17');
      expect(d.files, isEmpty);
      expect(d.replyHref, isNull);
      expect(d.hasForm, isFalse);
    });

    test('akce: čas, příloha, odpověď a formulář k vyřízení', () {
      final d = parseDetail(fixture('synthetic/detail_event.html'));
      expect(
        d.rows.singleWhere((r) => r.label == 'Datum a čas').text,
        '22. 12., od 8:15 do 12:05',
      );
      expect(d.files.single.name, 'Program dne.pdf');
      expect(
        d.files.single.href,
        '/handler/download/file00000000-0000-0000-0000-000000000002',
      );
      expect(d.replyHref, '/messages/reply?kind=datatemplate.event&oid=505');
      expect(d.hasForm, isTrue);
    });

    test('jiná stránka → FormatException; JSON tam a zpět', () {
      expect(() => parseDetail('<p>x</p>'), throwsFormatException);
      final d = parseDetail(fixture('synthetic/detail_event.html'));
      final back = DetailPage.fromJson(
        (jsonDecode(jsonEncode(d.toJson())) as Map).cast(),
      );
      expect(back.toJson(), d.toJson());
    });
  });

  Future<List<Uri>> pump(WidgetTester t, Widget child) async {
    t.view.physicalSize = const Size(375, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [htmlImageProvider.overrideWith((ref, src) async => null)],
        child: MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: Scaffold(body: SingleChildScrollView(child: child)),
        ),
      ),
    );
    await t.pumpAndSettle();
    return [];
  }

  group('formátovaný text', () {
    testWidgets('odstavce, tučné, odrážky a číslování', (t) async {
      await pump(
        t,
        RichHtml(
          '<p>Vezměte <strong>boty</strong><br>a čaj</p>'
          '<ul><li>první</li><li>druhá</li></ul><ol><li>krok</li></ol>',
          onLink: (_) {},
        ),
      );
      expect(find.text('Vezměte boty\na čaj', findRichText: true), findsOne);
      expect(find.text('•'), findsNWidgets(2));
      expect(find.text('1.'), findsOne);
      final span =
          (t
                  .widget<RichText>(
                    find.text('Vezměte boty\na čaj', findRichText: true).first,
                  )
                  .text)
              as TextSpan;
      var bold = false;
      span.visitChildren((s) {
        if (s is TextSpan && s.text == 'boty') {
          bold = s.style?.fontWeight == FontWeight.w700;
        }
        return true;
      });
      expect(bold, isTrue);
    });

    testWidgets('skripty a styly se neukážou, tabulka je text', (t) async {
      await pump(
        t,
        RichHtml(
          '<style>p{color:red}</style><script>alert(1)</script>'
          '<table><tr><td>Po</td><td>8:00</td></tr></table>volný text',
          onLink: (_) {},
        ),
      );
      expect(find.textContaining('alert', findRichText: true), findsNothing);
      expect(find.textContaining('color', findRichText: true), findsNothing);
      expect(find.textContaining('Po', findRichText: true), findsWidgets);
      expect(find.text('volný text', findRichText: true), findsOne);
    });

    testWidgets('odkaz funguje, javascript: ne', (t) async {
      final tapped = <Uri>[];
      await pump(
        t,
        RichHtml(
          '<p><a href="/materials/">materiály</a></p>'
          '<p><a href="javascript:alert(1)">past</a></p>',
          onLink: tapped.add,
        ),
      );
      await t.tap(find.text('materiály', findRichText: true));
      await t.tap(find.text('past', findRichText: true));
      expect(tapped, [Uri.parse('/materials/')]);
    });

    testWidgets('nekonečné slovo a rozbité HTML nepřetečou', (t) async {
      await pump(
        t,
        RichHtml(
          '<p>${'x' * 300}<b><i>neuzavřené<ul><li>${'y' * 200}',
          onLink: (_) {},
        ),
      );
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('zobrazení detailu na telefonu', (t) async {
    final d = parseDetail(fixture('synthetic/detail_event.html'));
    var web = 0;
    final opened = <String>[];
    await pump(
      t,
      DetailView(
        detail: d,
        onLink: (_) {},
        onFile: (f) => opened.add(f.name),
        onWeb: () => web++,
      ),
    );
    expect(find.text('Sportovní den'), findsOne);
    expect(find.text('hřiště'), findsOne);
    await t.ensureVisible(find.text('Program dne.pdf'));
    await t.tap(find.text('Program dne.pdf'));
    expect(opened, ['Program dne.pdf']);
    await t.ensureVisible(find.text('Vyřídit na webu'));
    await t.tap(find.text('Vyřídit na webu'));
    expect(web, 1);
    expect(t.takeException(), isNull);
  });
}
