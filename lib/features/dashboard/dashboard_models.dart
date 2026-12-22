import '../inbox/inbox_models.dart';

/// Položka „Nepřečtené“ nebo „K vyřízení“.
class NewsItem {
  const NewsItem({
    required this.title,
    required this.subtitle,
    required this.href,
    required this.kind,
    this.markReadHref,
  });

  final String title;
  final String subtitle;
  final String href;
  final InboxKind kind;

  /// Akce „označit jako přečtené“.
  final String? markReadHref;

  Map<String, Object?> toJson() => {
    't': title,
    's': subtitle,
    'u': href,
    'k': kind.name,
    'r': markReadHref,
  };

  factory NewsItem.fromJson(Map<String, Object?> j) => NewsItem(
    title: j['t']! as String,
    subtitle: j['s']! as String,
    href: j['u']! as String,
    kind: InboxKind.values.byName(j['k']! as String),
    markReadHref: j['r'] as String?,
  );
}

class RecentGrade {
  const RecentGrade({
    required this.code,
    required this.date,
    required this.raw,
    required this.href,
    this.weight,
    this.summary = false,
  });

  final String code;
  final String date;
  final String raw;
  final String href;
  final double? weight;
  final bool summary;

  Map<String, Object?> toJson() => {
    'c': code,
    'd': date,
    'm': raw,
    'u': href,
    'w': weight,
    's': summary,
  };

  factory RecentGrade.fromJson(Map<String, Object?> j) => RecentGrade(
    code: j['c']! as String,
    date: j['d']! as String,
    raw: j['m']! as String,
    href: j['u']! as String,
    weight: (j['w'] as num?)?.toDouble(),
    summary: j['s']! as bool,
  );
}

enum DayPresence { present, absent, event, notRecorded, unknown }

class AttendanceSummary {
  const AttendanceSummary({required this.week, required this.totals});
  final List<({String label, DayPresence state, String note})> week;
  final List<({String label, int count})> totals;

  Map<String, Object?> toJson() => {
    'week': [
      for (final w in week) [w.label, w.state.name, w.note],
    ],
    'totals': [
      for (final t in totals) [t.label, t.count],
    ],
  };

  factory AttendanceSummary.fromJson(Map<String, Object?> j) =>
      AttendanceSummary(
        week: [
          for (final w in (j['week']! as List).cast<List>())
            (
              label: w[0] as String,
              state: DayPresence.values.byName(w[1] as String),
              note: w[2] as String,
            ),
        ],
        totals: [
          for (final t in (j['totals']! as List).cast<List>())
            (label: t[0] as String, count: t[1] as int),
        ],
      );
}

class Achievement {
  const Achievement({
    required this.name,
    required this.date,
    required this.tier,
    this.xp,
    this.description = '',
  });

  final String name;
  final String date;

  /// Třída odznaku, např. `course-golden`.
  final String tier;
  final String? xp;
  final String description;

  Map<String, Object?> toJson() => {
    'n': name,
    'd': date,
    't': tier,
    'x': xp,
    'i': description,
  };

  factory Achievement.fromJson(Map<String, Object?> j) => Achievement(
    name: j['n']! as String,
    date: j['d']! as String,
    tier: j['t']! as String,
    xp: j['x'] as String?,
    description: j['i']! as String,
  );
}

/// Obsah hlavního panelu (rozvrh se bere z rozvrhu samotného).
class Dashboard {
  const Dashboard({
    this.unread = const [],
    this.unreadCount = 0,
    this.requiresAction = const [],
    this.actionUnknown = false,
    this.grades = const [],
    this.trends = const [],
    this.attendance,
    this.achievements = const [],
  });

  final List<NewsItem> unread;
  final int unreadCount;
  final List<NewsItem> requiresAction;

  /// V „K vyřízení“ něco je, ale nerozumíme tomu → odkázat na web.
  final bool actionUnknown;
  final List<RecentGrade> grades;

  /// Výšky sloupců trendu 0–1, od nejstaršího.
  final List<double> trends;
  final AttendanceSummary? attendance;
  final List<Achievement> achievements;

  Dashboard withUnread(List<NewsItem> items, int count) => Dashboard(
    unread: items,
    unreadCount: count,
    requiresAction: requiresAction,
    actionUnknown: actionUnknown,
    grades: grades,
    trends: trends,
    attendance: attendance,
    achievements: achievements,
  );

  Map<String, Object?> toJson() => {
    'unread': [for (final n in unread) n.toJson()],
    'count': unreadCount,
    'action': [for (final n in requiresAction) n.toJson()],
    'actionUnknown': actionUnknown,
    'grades': [for (final g in grades) g.toJson()],
    'trends': trends,
    'attendance': attendance?.toJson(),
    'achievements': [for (final a in achievements) a.toJson()],
  };

  factory Dashboard.fromJson(Map<String, Object?> j) {
    List<T> list<T>(String k, T Function(Map<String, Object?>) f) => [
      for (final x in j[k]! as List) f((x as Map).cast()),
    ];
    return Dashboard(
      unread: list('unread', NewsItem.fromJson),
      unreadCount: j['count']! as int,
      requiresAction: list('action', NewsItem.fromJson),
      actionUnknown: j['actionUnknown']! as bool,
      grades: list('grades', RecentGrade.fromJson),
      trends: [for (final t in j['trends']! as List) (t as num).toDouble()],
      attendance: j['attendance'] == null
          ? null
          : AttendanceSummary.fromJson((j['attendance']! as Map).cast()),
      achievements: list('achievements', Achievement.fromJson),
    );
  }
}
