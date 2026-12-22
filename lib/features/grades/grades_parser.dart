import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

import 'grade_models.dart';

// Struktura Edookitu (2026-12):
// /evaluation/ – předmět = `.cssHack-box ul.table_row`:
//   c1: `a.main-highlight[href*=courseId]` („AJ - Anglický jazyk“, u skupin
//       „PŘE 1 - 2.XYZ (PRE - Přeprava)“), `span.link_info` („AJ - 2.XYZ“),
//       učitel `p small`, docházka `div li small`,
//   c2: `th` = období, `.eval_arc[title]` = stupnice, `.arc` = průměr „1,57“,
//       známky = přímé `span` v `span.summary-list`: title „Téma, Váha: 0.4“ /
//       „Téma, Nehodnoceno“ / „“ (souhrnná, oranžová #ea8400, 140 %),
//       `.not-included-in-overall-eval` = „nez.“, `.day` = „(dnes)“;
//       bez hodnocení je v c2 jen „—“.
// /evaluation/listing – řádek `ul.anyCourse.course<id>.table_row`, id hodnocení
//   v `evaluationId=`, téma = poslední `p` v `div.bold strong`, známka
//   `span.evaluation > span[title="Váha: …"]`, c3: učitel `b`, datum v textu
//   („Čt 19. 11. 2026“) nebo v title `span.date-today` („Dnes“).

final _ws = RegExp(r'[\s   ]+');
String _clean(String s) => s.replaceAll(_ws, ' ').trim();

final _weight = RegExp(r'Váha:\s*([\d.,]+)\s*$');
final _date = RegExp(r'(\d{1,2})\.\s*(\d{1,2})\.\s*(\d{4})');

double? _num(String? s) =>
    s == null ? null : double.tryParse(s.replaceAll(',', '.').trim());

/// Text prvku bez „nez.“ a „(dnes)“, bez oddělovací čárky.
String _gradeText(Element e) {
  final c = e.clone(true);
  for (final x in c.querySelectorAll('.not-included-in-overall-eval, .day')) {
    x.remove();
  }
  return _clean(c.text).replaceFirst(RegExp(r',$'), '').trim();
}

bool _isSummary(Element e) =>
    e.querySelector('span[style*="ea8400"]') != null ||
    (e.attributes['style'] ?? '').contains('ea8400');

List<SubjectGrades> parseSubjects(String source) {
  final doc = html.parse(source);
  final out = <SubjectGrades>[];
  for (final box in doc.querySelectorAll('.cssHack-box')) {
    final a = box.querySelector('a.main-highlight[href*="courseId="]');
    if (a == null) continue;
    final courseId = RegExp(r'courseId=(\d+)')
        .firstMatch(a.attributes['href']!)!
        .group(1)!;
    final title = _clean(a.text);
    final info = box.querySelector('.link_info');
    String code, name;
    final dash = title.indexOf(' - ');
    if (info != null) {
      code = _clean(info.text).split(' - ').first;
      name = dash < 0 ? title : title.substring(dash + 3);
    } else {
      code = dash < 0 ? title : title.substring(0, dash);
      final paren = RegExp(r'\(([^)]*)\)\s*$').firstMatch(title);
      name = paren?.group(1) ?? (dash < 0 ? title : title.substring(dash + 3));
    }
    final teacher = box.querySelector('li.c1 > p small');
    final attendance = [
      for (final s in box.querySelectorAll('li.c1 div li small'))
        _clean(s.text),
    ];
    // Každé období (pololetí) = řádek s `th` a budíkem a pod ním známky.
    final headers = box.querySelectorAll('li.c2 th');
    for (final th in headers.isEmpty ? [null] : headers) {
      final head = th?.parent;
      final scope = head ?? box;
      final arc = scope.querySelector('.arc');
      final scaleTitle = scope.querySelector('.eval_arc')?.attributes['title'];
      final label = th == null ? '' : _clean(th.text);
      out.add(
        SubjectGrades(
          courseId: courseId,
          code: code,
          name: name,
          teacher: teacher == null ? null : _clean(teacher.text),
          periodLabel: label,
          shownAverage: _num(arc == null ? null : _clean(arc.text)),
          scale: scaleTitle == null
              ? GradeScale.standard
              : GradeScale.parse(scaleTitle),
          attendance: attendance,
          grades: _gradesOf(
            (head?.nextElementSibling ?? box).querySelector(
              'span.summary-list',
            ),
            '$courseId|$label',
          ),
        ),
      );
    }
  }
  return out;
}

List<Grade> _gradesOf(Element? list, String idPrefix) {
  final grades = <Grade>[];
  if (list == null) return grades;
  for (final item in list.children.where((c) => c.localName == 'span')) {
    final t = _clean(item.attributes['title'] ?? '');
    final raw = _gradeText(item);
    final topic = t
        .replaceFirst(RegExp(r',?\s*(Váha:\s*[\d.,]+|Nehodnoceno)\s*$'), '')
        .trim();
    grades.add(
      Grade(
        id: '$idPrefix|${grades.length}',
        raw: raw,
        value: parseGradeValue(raw),
        weight: _num(_weight.firstMatch(t)?.group(1)),
        topic: topic.isEmpty ? null : topic,
        summary: _isSummary(item),
        excluded: item.querySelector('.not-included-in-overall-eval') != null,
      ),
    );
  }
  return grades;
}

/// Položka „Výpisu hodnocení“ s předmětem, ke kterému patří.
class ListingEntry {
  const ListingEntry(this.courseId, this.grade);
  final String courseId;
  final Grade grade;
}

List<ListingEntry> parseListing(String source) {
  final doc = html.parse(source);
  final out = <ListingEntry>[];
  for (final ul in doc.querySelectorAll('ul.table_row')) {
    final course = RegExp(r'\bcourse(\d+)\b')
        .firstMatch(ul.className)
        ?.group(1);
    if (course == null) continue;
    final idSrc =
        (ul.attributes['onclick'] ?? '') +
        (ul.querySelector('a[href*="evaluationId="]')?.attributes['href'] ??
            '');
    final id = RegExp(r'evaluationId=(\d+)').firstMatch(idSrc)?.group(1);
    final ps = ul.querySelectorAll('li.c1 div.bold p');
    final topic = ps.isEmpty ? null : _clean(ps.last.text);
    final ev = ul.querySelector('li.c2 .evaluation');
    if (ev == null) continue;
    final inner = ev.querySelector('span[title]');
    final raw = _gradeText(ev);
    final c3 = ul.querySelector('li.c3');
    DateTime? date;
    for (final src in [
      c3?.querySelector('[title]')?.attributes['title'] ?? '',
      _clean(c3?.text ?? ''),
    ]) {
      final m = _date.firstMatch(_clean(src));
      if (m != null) {
        date = DateTime(int.parse(m[3]!), int.parse(m[2]!), int.parse(m[1]!));
        break;
      }
    }
    out.add(
      ListingEntry(
        course,
        Grade(
          id: id ?? '$course|${out.length}',
          raw: raw,
          value: parseGradeValue(raw),
          weight: _num(
            _weight.firstMatch(inner?.attributes['title'] ?? '')?.group(1),
          ),
          topic: topic,
          date: date,
          summary: _isSummary(ev),
          excluded: ev.querySelector('.not-included-in-overall-eval') != null,
          teacher: c3?.querySelector('b') == null
              ? null
              : _clean(c3!.querySelector('b')!.text),
        ),
      ),
    );
  }
  return out;
}

/// Doplní známkám z /evaluation/ datum, učitele a id z výpisu. Páruje
/// v rámci předmětu podle tématu, známky a váhy (výpis je od nejnovější,
/// stránka předmětů od nejstarší, proto se výpis prochází pozpátku).
List<SubjectGrades> mergeListing(
  List<SubjectGrades> subjects,
  List<ListingEntry> listing,
) {
  final used = <int>{};
  final ordered = listing.reversed.toList();

  int? find(SubjectGrades s, Grade g, {required bool strictTopic}) {
    for (var i = 0; i < ordered.length; i++) {
      if (used.contains(i)) continue;
      final e = ordered[i];
      final l = e.grade;
      if (e.courseId != s.courseId ||
          l.raw != g.raw ||
          l.weight != g.weight ||
          l.summary != g.summary) {
        continue;
      }
      if (strictTopic && !g.summary && l.topic != g.topic) continue;
      return i;
    }
    return null;
  }

  return [
    for (final s in subjects)
      s.withGrades([
        for (final g in s.grades)
          () {
            final i =
                find(s, g, strictTopic: true) ?? find(s, g, strictTopic: false);
            if (i == null) return g;
            used.add(i);
            final l = ordered[i].grade;
            return g.copyWith(id: l.id, date: l.date, teacher: l.teacher);
          }(),
      ]),
  ];
}
