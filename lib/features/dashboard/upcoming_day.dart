import '../timetable/timetable_models.dart';

/// Den z rozvrhu pro kartu na Přehledu.
class UpcomingDay {
  const UpcomingDay(this.day, this.week, this.lessons, this.events);
  final DateTime day;
  final TimetableWeek week;
  final List<Lesson> lessons;
  final List<TimetableEvent> events;
}

bool _same(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// „9:10“ v daný den; null, když čas chybí.
DateTime? _at(DateTime day, String? hm) {
  final p = hm?.split(':');
  if (p == null || p.length < 2) return null;
  final h = int.tryParse(p[0]), m = int.tryParse(p[1]);
  return h == null || m == null
      ? null
      : DateTime(day.year, day.month, day.day, h, m);
}

/// Čas hodiny podle zvonění, „07:30“–„09:10“ u dvouhodinovky.
({String? start, String? end}) lessonTime(TimetableWeek w, Lesson l) {
  String? start, end;
  for (final p in w.periods) {
    if (p.number == l.period) start = p.start;
    if (p.number == l.period + l.span - 1) end = p.end;
  }
  return (start: start, end: end);
}

/// Dnešek, dokud neskončí poslední hodina nebo akce; pak nejbližší další den,
/// kdy něco je.
UpcomingDay? upcomingDay(List<TimetableWeek> weeks, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  for (final w in weeks) {
    for (final d in w.days) {
      if (d.isBefore(today)) continue;
      final lessons = [
        for (final l in w.lessons)
          if (_same(l.day, d)) l,
      ]..sort((a, b) => a.period.compareTo(b.period));
      final events = [
        for (final e in w.events)
          if (_same(e.day, d)) e,
      ];
      if (lessons.isEmpty && events.isEmpty) continue;
      if (_same(d, today)) {
        bool running(DateTime? end) => end == null || end.isAfter(now);
        final left =
            lessons.any((l) => running(_at(d, lessonTime(w, l).end))) ||
            events.any((e) => e.allDay || running(_at(d, e.end)));
        if (!left) continue;
      }
      return UpcomingDay(d, w, lessons, events);
    }
  }
  return null;
}

/// První týden, ve kterém ještě něco čeká – hodina, nebo jen akce školy
/// (poslední den před prázdninami bývá bez hodin).
TimetableWeek? upcomingWeek(List<TimetableWeek> weeks, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  for (final w in weeks) {
    if (upcomingDay([w], now) != null ||
        w.events.any((e) => !e.day.isBefore(today))) {
      return w;
    }
  }
  return null;
}
