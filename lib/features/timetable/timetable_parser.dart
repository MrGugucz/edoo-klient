import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

import 'timetable_models.dart';

// Struktura stránky /timetable/ (Edookit, 2026-12):
// - popisky dnů: `.normalTextPrint` = „Po<br>14. 12.“ (bez roku; u aktuálního
//   týdne nadpis říká jen „Tento týden“, proto se pondělí bere odsud),
// - hodiny: `.period-time[title="1. 07:30–08:15"]`,
// - dlaždice: `a.lesson` se `span[data-lesson-id][data-day="2026_12_16"]`,
//   řádky `…row1_<n>` (předmět / „Zrušeno <s>TV</s>“), `row2` (učitel,
//   při suplování `<span #ea8400>nový</span> <s>původní</s>`), `row3` (učebna),
//   změna = oranžový rámeček `#ea8400` ve stylu, štítky = span s background-color,
// - vodorovná pozice dlaždice (`data-posLeft`) je úměrná ČASU, ne pořadí hodiny,
//   proto se hodina určuje z času v popisku `#<data-hash>longDesc<j>`
//   (poslední řádek „Út 15. 12. 08:25–09:10“; mají ho i zrušené hodiny),
// - pořadové číslo dlaždice `j` (`data-j`, = číslo v `boxId<j>`, `row1_<j>`,
//   `longDesc<j>`) se NEshoduje s `data-id`, jakmile je v týdnu akce,
// - hodina nahrazená akcí: řádek 1 = „<b>Událost</b> <s>ČJL</s>“ (jako „Zrušeno“),
// - akce školy: `a.lesson.event` s prázdným `data-lesson-id`, název v řádku 1,
//   čas v popisku („Čt 3. 12. 00:00–23:59“), odkaz na detail v `href`,
// - detail: `#lesson-info-<lessonId>` (okno „Informace o hodině“).

final _ws = RegExp(r'[\s   ]+');
String _clean(String s) => s.replaceAll(_ws, ' ').trim();

final _dayLabel = RegExp(
  r'^(Po|Út|St|Čt|Pá|So|Ne)\s*(\d{1,2})\.\s*(\d{1,2})\.',
);
final _periodTitle = RegExp(
  r'(\d+)\.\s*(\d{1,2}):(\d{2})\s*[–-]\s*(\d{1,2}):(\d{2})',
);
final _timeRange = RegExp(r'(\d{1,2}):(\d{2})\s*[–-]\s*(\d{1,2}):(\d{2})');

String _hm(String h, String m) => '${h.padLeft(2, '0')}:$m';
int _min(String hm) {
  final p = hm.split(':');
  return int.parse(p[0]) * 60 + int.parse(p[1]);
}

/// Datum bez roku → nejbližší k [anchor] (přechod prosinec/leden).
DateTime _withYear(int day, int month, DateTime anchor) {
  DateTime? best;
  for (final y in [anchor.year - 1, anchor.year, anchor.year + 1]) {
    final d = DateTime(y, month, day);
    if (best == null ||
        d.difference(anchor).abs() < best.difference(anchor).abs()) {
      best = d;
    }
  }
  return best!;
}

final _boxId = RegExp(r'boxId(\d+)$');

/// Pořadové číslo dlaždice, kterým jsou pojmenované její řádky a popisek.
String? _tileKey(Element tile) =>
    tile.attributes['data-j'] ??
    _boxId.firstMatch(tile.id)?.group(1) ??
    tile.attributes['data-id'];

Element? _row(Element tile, int n) {
  final key = _tileKey(tile);
  for (final e in tile.querySelectorAll('[id]')) {
    if (e.id.endsWith('row${n}_$key')) return e;
  }
  return null;
}

List<String> _divLines(Element? e) => [
  if (e != null)
    for (final d in e.children.where((c) => c.localName == 'div'))
      if (_clean(d.text).isNotEmpty) _clean(d.text),
];

TimetableWeek parseTimetableWeek(
  String source, {
  required DateTime expectedMonday,
}) {
  final doc = html.parse(source);

  final days = <DateTime>[];
  for (final e in doc.querySelectorAll('.normalTextPrint')) {
    final m = _dayLabel.firstMatch(_clean(e.text));
    if (m == null) continue;
    final d = _withYear(int.parse(m[2]!), int.parse(m[3]!), expectedMonday);
    if (!days.contains(d)) days.add(d);
  }
  if (days.isEmpty) {
    throw const FormatException('Stránka neobsahuje rozvrh (chybí dny týdne)');
  }
  days.sort();
  final first = days.first;
  final monday = first.subtract(Duration(days: first.weekday - 1));

  final periods = <Period>[];
  for (final e in doc.querySelectorAll('.period-time[title]')) {
    final m = _periodTitle.firstMatch(_clean(e.attributes['title']!));
    if (m == null) continue;
    final n = int.parse(m[1]!);
    if (periods.any((p) => p.number == n)) continue;
    periods.add(
      Period(number: n, start: _hm(m[2]!, m[3]!), end: _hm(m[4]!, m[5]!)),
    );
  }
  periods.sort((a, b) => a.number.compareTo(b.number));

  final lessons = <Lesson>[];
  final events = <TimetableEvent>[];
  for (final tile in doc.querySelectorAll('a.lesson')) {
    final marker = tile.querySelector('span[data-lesson-id]');
    final dayAttr = marker?.attributes['data-day'];
    if (marker == null || dayAttr == null) continue;
    final id = marker.attributes['data-lesson-id']!;
    final dp = dayAttr.split('_').map(int.parse).toList();
    final day = DateTime(dp[0], dp[1], dp[2]);
    final hover = doc.getElementById(
      '${tile.attributes['data-hash']}longDesc${_tileKey(tile)}',
    );

    if (tile.classes.contains('event') || id.isEmpty) {
      final title = _clean(_row(tile, 1)?.text ?? '');
      if (title.isEmpty) continue;
      final t = _timeRange.firstMatch(_clean(hover?.text ?? ''));
      events.add(
        TimetableEvent(
          day: day,
          title: title,
          allDay:
              tile.attributes['data-allDayStart'] == '1' ||
              tile.attributes['data-alldaystart'] == '1',
          start: t == null ? null : _hm(t[1]!, t[2]!),
          end: t == null ? null : _hm(t[3]!, t[4]!),
          href: tile.attributes['href'],
        ),
      );
      continue;
    }

    // Řádek 1: předmět, nebo „<span #ea8400><b>Zrušeno|Událost</b></span> <s>TV</s>“.
    final row1 = _row(tile, 1);
    final row1Text = _clean(row1?.text ?? '');
    final reasonEl =
        row1?.querySelector('span[style*="ea8400"] b') ??
        row1?.querySelector('span[style*="ea8400"]');
    final struckSubject = row1?.querySelector('s');
    final cancelled =
        (reasonEl != null && struckSubject != null) ||
        row1Text.contains('Zrušeno');
    final cancelReason = !cancelled
        ? null
        : reasonEl != null
        ? _clean(reasonEl.text)
        : 'Zrušeno';
    final subject = cancelled
        ? _clean(struckSubject?.text ?? row1Text.replaceAll(cancelReason!, ''))
        : row1Text;

    // Řádky učitele a učebny: při změně `<span #ea8400>nové</span> <s>původní</s>`.
    (String, String?) changedRow(Element? row) {
      final sub = row?.querySelector('span[style*="ea8400"]');
      final struck = row?.querySelector('s');
      if (sub == null) return (_clean(row?.text ?? ''), null);
      return (_clean(sub.text), struck == null ? null : _clean(struck.text));
    }

    final (teacher, originalTeacher) = changedRow(_row(tile, 2));
    final (room, originalRoom) = changedRow(_row(tile, 3));

    final badges = [
      for (final b in tile.querySelectorAll('span[style*="background-color"]'))
        if (_clean(b.text).isNotEmpty) _clean(b.text),
    ];

    // Čas: popisek dlaždice, jinak okno detailu.
    final detail = _divLines(doc.getElementById('lesson-info-$id'));
    final hoverLines = _divLines(hover);
    final time =
        _timeRange.firstMatch(hoverLines.isEmpty ? '' : hoverLines.last) ??
        _timeRange.firstMatch(detail.isEmpty ? '' : detail.first);

    var period = 0;
    var span = 1;
    if (time != null && periods.isNotEmpty) {
      final s = _min(_hm(time[1]!, time[2]!));
      final e = _min(_hm(time[3]!, time[4]!));
      for (final p in periods) {
        if (_min(p.start) <= s) period = p.number;
      }
      if (period == 0) period = periods.first.number;
      span = periods
          .where((p) => _min(p.start) >= s && _min(p.start) < e)
          .length
          .clamp(1, periods.length);
    } else {
      final left =
          double.tryParse(
            tile.attributes['data-posLeft'] ??
                tile.attributes['data-posleft'] ??
                '',
          ) ??
          0;
      final size = double.tryParse(tile.attributes['data-size'] ?? '') ?? 1;
      period = (left / size).floor() + 1;
    }

    String? group;
    for (final l in detail) {
      final m = RegExp('^${RegExp.escape(subject)} - (.+)\$').firstMatch(l);
      if (m != null) {
        group = m[1];
        break;
      }
    }

    lessons.add(
      Lesson(
        id: id,
        day: day,
        period: period,
        span: span,
        subject: subject,
        teacher: teacher.isEmpty ? null : teacher,
        originalTeacher: originalTeacher,
        room: room.isEmpty ? null : room,
        originalRoom: originalRoom,
        group: group,
        changed: (tile.attributes['style'] ?? '').contains('#ea8400'),
        cancelled: cancelled,
        cancelReason: cancelReason,
        badges: badges,
        detailLines: detail.isNotEmpty ? detail : hoverLines,
      ),
    );
  }
  lessons.sort((a, b) {
    final c = a.day.compareTo(b.day);
    return c != 0 ? c : a.period.compareTo(b.period);
  });

  return TimetableWeek(
    monday: monday,
    periods: periods,
    days: days,
    lessons: lessons,
    events: events,
  );
}
