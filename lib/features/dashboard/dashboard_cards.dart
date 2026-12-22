import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../inbox/inbox_tile.dart' show kindLook;
import '../timetable/lesson_sheet.dart';
import '../timetable/timetable_models.dart';
import 'dashboard_models.dart';
import 'upcoming_day.dart';

/// Karta Přehledu s nadpisem, který vede do příslušné sekce.
class DashCard extends StatelessWidget {
  const DashCard({
    super.key,
    required this.title,
    required this.child,
    this.badge,
    this.onOpen,
  });

  final String title;
  final Widget child;
  final int? badge;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final e = context.edoo;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: onOpen,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 10, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if ((badge ?? 0) > 0)
                          Container(
                            margin: const EdgeInsets.only(left: 8),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: e.gradeSummary,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '$badge',
                              style: const TextStyle(
                                color: Colors.black,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (onOpen != null)
                    Icon(Icons.chevron_right, size: 20, color: e.muted),
                ],
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// Nepřečtené / K vyřízení.
class NewsList extends StatelessWidget {
  const NewsList({
    super.key,
    required this.items,
    required this.emptyText,
    required this.onOpen,
    this.onRead,
    this.footer,
  });

  final List<NewsItem> items;
  final String emptyText;
  final void Function(NewsItem) onOpen;
  final void Function(NewsItem)? onRead;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final e = context.edoo;
    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child:
            footer ??
            Row(
              children: [
                Icon(Icons.check_circle_outline, color: e.gaugeGood),
                const SizedBox(width: 10),
                Text(emptyText, style: TextStyle(color: e.muted)),
              ],
            ),
      );
    }
    return Column(
      children: [
        for (final n in items)
          ListTile(
            leading: Builder(
              builder: (context) {
                final (icon, color) = kindLook(n.kind, e);
                return Icon(icon, color: color);
              },
            ),
            title: Text(n.title, maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: n.subtitle.isEmpty ? null : Text(n.subtitle),
            onTap: () => onOpen(n),
            trailing: onRead == null || n.markReadHref == null
                ? null
                : IconButton(
                    tooltip: 'Označit jako přečtené',
                    icon: const Icon(Icons.done, size: 20),
                    onPressed: () => onRead!(n),
                  ),
          ),
        const SizedBox(height: 6),
      ],
    );
  }
}

/// Pás posledních známek; nejnovější vpravo a hned vidět.
class GradesStrip extends StatelessWidget {
  const GradesStrip({super.key, required this.grades, required this.onOpen});
  final List<RecentGrade> grades;
  final void Function(RecentGrade) onOpen;

  @override
  Widget build(BuildContext context) {
    final e = context.edoo;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return SizedBox(
      height: 84 * scale.clamp(1, 2),
      child: ListView(
        scrollDirection: Axis.horizontal,
        reverse: true,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        children: [
          for (final g in grades.reversed)
            InkWell(
              onTap: () => onOpen(g),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 9),
                child: Column(
                  children: [
                    Text(g.code, style: const TextStyle(fontSize: 13)),
                    Text(
                      g.date,
                      style: TextStyle(fontSize: 11, color: e.muted),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      g.raw.startsWith('Neh') ? 'N' : g.raw,
                      style: TextStyle(
                        fontSize: g.summary ? 27 : 23,
                        fontWeight: g.summary
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: g.summary ? e.gradeSummary : e.gradeNormal,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Sloupečky „Trendy v prospěchu“.
class TrendBars extends StatelessWidget {
  const TrendBars({super.key, required this.values});
  final List<double> values;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 56,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final v in values)
          Flexible(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 18),
              margin: const EdgeInsets.symmetric(horizontal: 2),
              height: 56 * v.clamp(0.04, 1),
              decoration: const BoxDecoration(
                color: Color(0xFF1FB2C6),
                borderRadius: BorderRadius.vertical(top: Radius.circular(3)),
              ),
            ),
          ),
      ],
    ),
  );
}

/// Hodiny a akce jednoho dne.
class DayLessons extends StatelessWidget {
  const DayLessons({super.key, required this.day, required this.onEvent});
  final UpcomingDay day;
  final void Function(TimetableEvent) onEvent;

  @override
  Widget build(BuildContext context) {
    final e = context.edoo;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final ev in day.events)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: EventStrip(
                ev,
                onTap: ev.href == null ? null : () => onEvent(ev),
              ),
            ),
          for (final l in day.lessons)
            InkWell(
              onTap: () => showLessonSheet(context, l),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    SizedBox(
                      width: 48,
                      child: Text(
                        lessonTime(day.week, l).start ?? '${l.period}.',
                        style: TextStyle(color: e.muted, fontSize: 13),
                      ),
                    ),
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              l.subject,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: l.cancelled ? e.muted : null,
                                decoration: l.cancelled
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                          ),
                          if (l.badges.isNotEmpty)
                            Flexible(
                              child: Padding(
                                padding: const EdgeInsets.only(left: 6),
                                child: LessonBadge(l.badges.first, small: true),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l.cancelled
                            ? (l.cancelReason ?? 'Zrušeno')
                            : [
                                l.teacher,
                                l.room,
                              ].whereType<String>().join(' · '),
                        maxLines: 1,
                        textAlign: TextAlign.end,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: l.cancelled || l.changed ? e.changed : e.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class AttendanceView extends StatelessWidget {
  const AttendanceView({super.key, required this.data});
  final AttendanceSummary data;

  @override
  Widget build(BuildContext context) {
    final e = context.edoo;
    Color color(DayPresence s) => switch (s) {
      DayPresence.present => e.gaugeGood,
      DayPresence.absent => e.gaugeBad,
      DayPresence.event => const Color(0xFF26A5B8),
      _ => e.cardBorder,
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              for (final d in data.week)
                Tooltip(
                  message: d.note,
                  child: Container(
                    width: 36,
                    height: 36,
                    margin: const EdgeInsets.only(right: 6),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: color(d.state),
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      d.label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color:
                            const {
                              DayPresence.present,
                              DayPresence.absent,
                              DayPresence.event,
                            }.contains(d.state)
                            ? Colors.black
                            : null,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 24,
            runSpacing: 8,
            children: [
              for (final t in data.totals)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${t.count}',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      t.label,
                      style: TextStyle(fontSize: 12, color: e.muted),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

Color tierColor(String tier) => tier.contains('gold')
    ? const Color(0xFFE5B93C)
    : tier.contains('silver')
    ? const Color(0xFFB4BCC6)
    : tier.contains('bronze')
    ? const Color(0xFFC98A56)
    : const Color(0xFF6EA4FF);

class AchievementsView extends StatelessWidget {
  const AchievementsView({super.key, required this.items});
  final List<Achievement> items;

  void _show(BuildContext context, Achievement a) => showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      icon: Icon(Icons.emoji_events, size: 44, color: tierColor(a.tier)),
      title: Text(a.name),
      content: Text(
        [
          a.description,
          [a.date, ?a.xp].join(' · '),
        ].where((s) => s.isNotEmpty).join('\n\n'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('Zavřít'),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
    child: Wrap(
      children: [
        for (final a in items)
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => _show(context, a),
            child: SizedBox(
              width: 104,
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Column(
                  children: [
                    Icon(
                      Icons.emoji_events,
                      size: 34,
                      color: tierColor(a.tier),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      a.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
