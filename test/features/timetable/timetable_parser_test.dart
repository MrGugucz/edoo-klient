import 'dart:convert';

import 'package:edoo_klient/features/timetable/timetable_models.dart';
import 'package:edoo_klient/features/timetable/timetable_parser.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures.dart';

void main() {
  late TimetableWeek week;
  setUpAll(
    () => week = parseTimetableWeek(
      fixture('timetable_week.html'),
      expectedMonday: DateTime(2026, 12, 14),
    ),
  );

  Lesson at(DateTime day, int period) =>
      week.lessons.firstWhere((l) => l.day == day && l.period == period);

  test('týden: pondělí, dny a hodiny', () {
    expect(week.monday, DateTime(2026, 12, 14));
    expect(week.days, hasLength(5));
    expect(week.days.last, DateTime(2026, 12, 18));
    expect(week.periods, hasLength(7));
    final p = week.periods.first;
    expect((p.number, p.start, p.end), (1, '07:30', '08:15'));
    expect(week.periods[5].end, '13:20');
  });

  test('Po 14. 12., 1. hodina: PRX u Fia', () {
    final l = at(DateTime(2026, 12, 14), 1);
    expect(l.subject, 'PRX');
    expect(l.teacher, 'Fia');
    expect(l.changed, isFalse);
    expect(l.cancelled, isFalse);
  });

  test('St 16. 12., 5. hodina: EKO se změnou a štítkem písemky', () {
    final l = at(DateTime(2026, 12, 16), 5);
    expect(l.subject, 'EKO');
    expect(l.changed, isTrue);
    expect(l.teacher, 'Zit'); // suplující, ne přeškrtnutý
    expect(l.room, '170');
    expect(l.badges, contains(startsWith('Pís.')));
  });

  test('Út 15. 12., 2. hodina: TV se suplováním', () {
    final l = at(DateTime(2026, 12, 15), 2);
    expect(l.subject, 'TV');
    expect(l.teacher, 'Bea');
    expect(l.room, 'tv');
    expect(l.group, '2.XYZ');
    expect(l.originalTeacher, 'Bru');
  });

  test('změna učebny: nová učebna a přeškrtnutá původní zvlášť', () {
    final l = week.lessons.singleWhere((l) => l.id == '679040');
    expect(l.room, '179 int-4');
    expect(l.originalRoom, '319 int-2');
    expect(l.changed, isTrue);
  });

  test('Čt 17. 12. má zrušenou hodinu s původním předmětem', () {
    final c = week.lessons
        .where((l) => l.day == DateTime(2026, 12, 17) && l.cancelled)
        .toList();
    expect(c, isNotEmpty);
    expect(c.first.subject, 'TV');
    expect(c.first.period, greaterThan(0));
  });

  test('každá hodina má detail a platné číslo hodiny', () {
    expect(week.lessons, hasLength(32));
    for (final l in week.lessons) {
      expect(l.detailLines, isNotEmpty, reason: l.id);
      expect(l.period, inInclusiveRange(1, 7), reason: l.id);
      expect(l.span, greaterThanOrEqualTo(1));
    }
    expect(week.lessons.where((l) => l.room == '170'), isNotEmpty);
  });

  test('prázdný týden přes Nový rok', () {
    final w = parseTimetableWeek(
      fixture('timetable_week_empty.html'),
      expectedMonday: DateTime(2026, 12, 28),
    );
    expect(w.lessons, isEmpty);
    expect(w.monday, DateTime(2026, 12, 28));
    expect(w.days.last, DateTime(2027, 1, 1));
  });

  test('stránka bez rozvrhu → FormatException', () {
    expect(
      () => parseTimetableWeek(
        fixture('login_page.html'),
        expectedMonday: DateTime(2026, 12, 14),
      ),
      throwsFormatException,
    );
  });

  test('JSON round-trip', () {
    final back = TimetableWeek.fromJson(
      jsonDecode(jsonEncode(week.toJson())) as Map<String, dynamic>,
    );
    expect(back.lessons, hasLength(week.lessons.length));
    expect(back.monday, week.monday);
    expect(back.periods.first.start, '07:30');
    expect(back.lessons.first.detailLines, week.lessons.first.detailLines);
  });

  group('týden s akcemi (30. 11. 2026)', () {
    late TimetableWeek ev;
    setUpAll(
      () => ev = parseTimetableWeek(
        fixture('timetable_week_events.html'),
        expectedMonday: DateTime(2026, 11, 30),
      ),
    );

    test('dlaždice za akcí mají správné řádky i časy (klíč data-j)', () {
      final dot = ev.lessons.singleWhere((l) => l.id == '679285');
      expect(dot.subject, 'DOT');
      expect(dot.teacher, 'Hrd');
      expect(dot.room, '170');
      expect(dot.day, DateTime(2026, 12, 4));
      expect(dot.period, 1);
      for (final l in ev.lessons) {
        expect(l.subject, isNotEmpty, reason: 'lekce ${l.id}');
      }
    });

    test('„Událost“ = hodina nahrazená akcí, s důvodem', () {
      final c = ev.lessons.singleWhere((l) => l.id == '679253');
      expect(c.subject, 'ČJL');
      expect(c.cancelled, isTrue);
      expect(c.cancelReason, 'Událost');
      final z = ev.lessons.singleWhere((l) => l.id == '679221');
      expect(z.cancelReason, 'Zrušeno');
    });

    test('celodenní akce není hodina, ale událost dne', () {
      expect(ev.lessons.where((l) => l.id.isEmpty), isEmpty);
      final e = ev.events.single;
      expect(e.title, 'Výstava Praha');
      expect(e.day, DateTime(2026, 12, 3));
      expect(e.allDay, isTrue);
      expect(e.href, '/timetable/detail?event=1472');
    });

    test('JSON round-trip zachová akce', () {
      final back = TimetableWeek.fromJson(
        jsonDecode(jsonEncode(ev.toJson())) as Map<String, dynamic>,
      );
      expect(back.events.single.title, 'Výstava Praha');
      expect(
        back.lessons.firstWhere((l) => l.id == '679253').cancelReason,
        'Událost',
      );
    });
  });
}
