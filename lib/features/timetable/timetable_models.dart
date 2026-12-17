DateTime _day(String s) => DateTime.parse(s);
String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Vyučovací hodina v rozvrhu školy (číslo a čas od–do jako „HH:MM“).
class Period {
  const Period({required this.number, required this.start, required this.end});
  final int number;
  final String start;
  final String end;

  Map<String, dynamic> toJson() => {'n': number, 's': start, 'e': end};
  factory Period.fromJson(Map<String, dynamic> j) => Period(
    number: j['n'] as int,
    start: j['s'] as String,
    end: j['e'] as String,
  );
}

class Lesson {
  const Lesson({
    required this.id,
    required this.day,
    required this.period,
    this.span = 1,
    required this.subject,
    this.teacher,
    this.originalTeacher,
    this.room,
    this.originalRoom,
    this.group,
    this.changed = false,
    this.cancelled = false,
    this.cancelReason,
    this.badges = const [],
    this.detailLines = const [],
  });

  final String id;
  final DateTime day;
  final int period;
  final int span;
  final String subject;
  final String? teacher;

  /// Původní (přeškrtnutý) učitel při suplování.
  final String? originalTeacher;
  final String? room;

  /// Původní (přeškrtnutá) učebna při změně učebny.
  final String? originalRoom;
  final String? group;
  final bool changed;
  final bool cancelled;

  /// Proč hodina neprobíhá, jak to píše web: „Zrušeno“, „Událost“…
  final String? cancelReason;

  /// Barevné štítky na dlaždici (např. „Pís. - Zásobování“).
  final List<String> badges;

  /// Řádky okna „Informace o hodině“.
  final List<String> detailLines;

  Map<String, dynamic> toJson() => {
    'id': id,
    'day': _iso(day),
    'p': period,
    'span': span,
    'subj': subject,
    't': teacher,
    'ot': originalTeacher,
    'r': room,
    'or': originalRoom,
    'g': group,
    'ch': changed,
    'x': cancelled,
    'xr': cancelReason,
    'b': badges,
    'd': detailLines,
  };

  factory Lesson.fromJson(Map<String, dynamic> j) => Lesson(
    id: j['id'] as String,
    day: _day(j['day'] as String),
    period: j['p'] as int,
    span: j['span'] as int? ?? 1,
    subject: j['subj'] as String,
    teacher: j['t'] as String?,
    originalTeacher: j['ot'] as String?,
    room: j['r'] as String?,
    originalRoom: j['or'] as String?,
    group: j['g'] as String?,
    changed: j['ch'] as bool? ?? false,
    cancelled: j['x'] as bool? ?? false,
    cancelReason: j['xr'] as String?,
    badges: [...?(j['b'] as List?)?.cast<String>()],
    detailLines: [...?(j['d'] as List?)?.cast<String>()],
  );
}

/// Akce školy v rozvrhu (výstava, exkurze…), ne vyučovací hodina.
class TimetableEvent {
  const TimetableEvent({
    required this.day,
    required this.title,
    this.allDay = false,
    this.start,
    this.end,
    this.href,
  });

  final DateTime day;
  final String title;
  final bool allDay;
  final String? start;
  final String? end;

  /// Odkaz na detail akce na webu.
  final String? href;

  Map<String, dynamic> toJson() => {
    'day': _iso(day),
    'title': title,
    'all': allDay,
    's': start,
    'e': end,
    'href': href,
  };

  factory TimetableEvent.fromJson(Map<String, dynamic> j) => TimetableEvent(
    day: _day(j['day'] as String),
    title: j['title'] as String,
    allDay: j['all'] as bool? ?? false,
    start: j['s'] as String?,
    end: j['e'] as String?,
    href: j['href'] as String?,
  );
}

class TimetableWeek {
  const TimetableWeek({
    required this.monday,
    required this.periods,
    required this.days,
    required this.lessons,
    this.events = const [],
  });

  final DateTime monday;

  /// Prázdný týden (prázdniny) hodiny nemá – UI použije poslední známé.
  final List<Period> periods;
  final List<DateTime> days;
  final List<Lesson> lessons;
  final List<TimetableEvent> events;

  Map<String, dynamic> toJson() => {
    'monday': _iso(monday),
    'periods': [for (final p in periods) p.toJson()],
    'days': [for (final d in days) _iso(d)],
    'lessons': [for (final l in lessons) l.toJson()],
    'events': [for (final e in events) e.toJson()],
  };

  factory TimetableWeek.fromJson(Map<String, dynamic> j) => TimetableWeek(
    monday: _day(j['monday'] as String),
    periods: [
      for (final p in j['periods'] as List)
        Period.fromJson((p as Map).cast<String, dynamic>()),
    ],
    days: [for (final d in j['days'] as List) _day(d as String)],
    lessons: [
      for (final l in j['lessons'] as List)
        Lesson.fromJson((l as Map).cast<String, dynamic>()),
    ],
    events: [
      for (final e in (j['events'] as List?) ?? const [])
        TimetableEvent.fromJson((e as Map).cast<String, dynamic>()),
    ],
  );
}
