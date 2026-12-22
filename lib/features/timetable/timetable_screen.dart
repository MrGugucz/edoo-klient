import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/sync/cached_resource.dart';
import '../../core/theme.dart';
import '../../ui/fade_in.dart';
import '../../ui/skeleton.dart';
import '../../ui/status_message.dart';
import '../../ui/sync_bar.dart';
import '../shell/native_routes.dart';
import '../shell/tab_reselect.dart';
import 'lesson_sheet.dart';
import 'timetable_models.dart';
import 'timetable_providers.dart';

const _origin = 1000; // stránka PageView pro aktuální týden
const _dayNames = ['Po', 'Út', 'St', 'Čt', 'Pá', 'So', 'Ne'];

String _dm(DateTime d) => '${d.day}. ${d.month}.';
DateTime _plus(DateTime d, int days) => DateTime(d.year, d.month, d.day + days);
int _dayIndex(DateTime d) => (d.weekday - 1).clamp(0, 4);
bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

enum _Mode { week, day }

/// Rozvrh: týdny v PageView (okamžitě z cache, obnova na pozadí),
/// mřížka jako na webu, na úzké obrazovce denní seznam.
class TimetableScreen extends ConsumerStatefulWidget {
  const TimetableScreen({super.key});

  @override
  ConsumerState<TimetableScreen> createState() => _TimetableScreenState();
}

class _TimetableScreenState extends ConsumerState<TimetableScreen> {
  final _pages = PageController(initialPage: _origin);
  int _page = _origin;
  _Mode? _mode; // null = podle šířky
  late int _day = _dayIndex(ref.read(todayProvider));
  ValueListenable<int>? _reselect;

  int get _offset => _page - _origin;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final r = TabReselect.of(context);
    if (r != _reselect) {
      _reselect?.removeListener(_goToday);
      _reselect = r?..addListener(_goToday);
    }
  }

  @override
  void dispose() {
    _reselect?.removeListener(_goToday);
    _pages.dispose();
    super.dispose();
  }

  void _goToday() {
    setState(() => _day = _dayIndex(ref.read(todayProvider)));
    if (_pages.hasClients) {
      _pages.animateToPage(
        _origin,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _step(int d) => _pages.animateToPage(
    _page + d,
    duration: const Duration(milliseconds: 280),
    curve: Curves.easeOutCubic,
  );

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(timetableRepositoryProvider);
    ref.watch(todayProvider); // nový den → přepočítat týdny
    ref.listen(todayProvider, (old, today) {
      // Kdo se díval na „dnešek“, uvidí nový; ručně vybraný den zůstane.
      if (old != null && _day == _dayIndex(old)) {
        setState(() => _day = _dayIndex(today));
      }
    });
    // Návrat do aplikace / na záložku → obnovit, pokud data zestárla.
    ref.listen(pageRefreshProvider, (_, _) => repo.fetchWeek(_offset));
    final monday = repo.mondayFor(_offset);
    final friday = _plus(monday, 4);
    final title = _offset == 0
        ? 'Tento týden'
        : _offset == 1
        ? 'Příští týden'
        : _offset == -1
        ? 'Minulý týden'
        : 'Týden od ${_dm(monday)} do ${_dm(friday)}';

    return LayoutBuilder(
      builder: (context, box) {
        final mode = _mode ?? (box.maxWidth < 600 ? _Mode.day : _Mode.week);
        return Scaffold(
          appBar: AppBar(
            title: const Text('Rozvrh'),
            actions: [
              if (_offset != 0)
                IconButton(
                  tooltip: 'Dnes',
                  icon: const Icon(Icons.today),
                  onPressed: _goToday,
                ),
              IconButton(
                tooltip: mode == _Mode.week ? 'Denní pohled' : 'Týdenní pohled',
                icon: Icon(
                  mode == _Mode.week
                      ? Icons.view_agenda_outlined
                      : Icons.calendar_view_week,
                ),
                onPressed: () => setState(
                  () => _mode = mode == _Mode.week ? _Mode.day : _Mode.week,
                ),
              ),
              IconButton(
                tooltip: 'Obnovit',
                icon: const Icon(Icons.refresh),
                onPressed: () => repo.fetchWeek(_offset, force: true),
              ),
            ],
          ),
          body: Column(
            children: [
              _Header(
                title: title,
                subtitle: _offset.abs() <= 1
                    ? '${_dm(monday)} – ${_dm(friday)}'
                    : null,
                onPrev: () => _step(-1),
                onNext: () => _step(1),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _pages,
                  scrollBehavior: ScrollConfiguration.of(context)
                      .copyWith(dragDevices: PointerDeviceKind.values.toSet()),
                  onPageChanged: (p) {
                    setState(() => _page = p);
                    repo.fetchWeek(p - _origin);
                  },
                  itemBuilder: (_, p) => _WeekPage(
                    offset: p - _origin,
                    mode: mode,
                    day: _day,
                    onDay: (d) => setState(() => _day = d),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    required this.subtitle,
    required this.onPrev,
    required this.onNext,
  });

  final String title;
  final String? subtitle;
  final VoidCallback onPrev, onNext;

  @override
  Widget build(BuildContext context) {
    final e = context.edoo;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 8, 4),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Předchozí týden',
            onPressed: onPrev,
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(
            child: FadeIn(
              key: ValueKey(title),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: TextStyle(fontSize: 12, color: e.muted),
                    ),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: 'Další týden',
            onPressed: onNext,
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
    );
  }
}

class _WeekPage extends ConsumerWidget {
  const _WeekPage({
    required this.offset,
    required this.mode,
    required this.day,
    required this.onDay,
  });

  final int offset;
  final _Mode mode;
  final int day;
  final ValueChanged<int> onDay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(timetableRepositoryProvider);
    ref.watch(todayProvider);
    final st = ref.watch(timetableWeekProvider(repo.mondayFor(offset))).value;
    final week = st?.data;

    Widget content;
    if (week == null) {
      final failed =
          st != null && !st.refreshing && (st.offline || st.error != null);
      content = failed
          ? LoadFailed(
              state: st,
              errorText: 'Rozvrh se nepodařilo načíst',
              onRetry: () => repo.fetchWeek(offset, force: true),
            )
          : const _GridSkeleton();
    } else if (week.lessons.isEmpty) {
      content = week.events.isEmpty
          ? const StatusMessage(icon: Icons.beach_access, text: 'Žádné hodiny')
          : _EventList(events: week.events);
    } else {
      content = mode == _Mode.week
          ? _WeekGrid(week: week)
          : _DayList(week: week, day: day, onDay: onDay);
    }

    return Column(
      children: [
        SyncBar(state: st as ResourceState<Object?>?),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => repo.fetchWeek(offset, force: true),
            child: FadeIn(
              key: ValueKey('${week == null}-${mode.name}'),
              child: content,
            ),
          ),
        ),
      ],
    );
  }
}

/// Týden bez vyučování, ale s akcemi školy.
class _EventList extends StatelessWidget {
  const _EventList({required this.events});
  final List<TimetableEvent> events;

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(color: context.edoo.muted);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        for (final ev in events) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
            child: Text(
              '${_dayNames[ev.day.weekday - 1]} ${_dm(ev.day)}',
              style: muted,
            ),
          ),
          EventStrip(
            ev,
            onTap: ev.href == null
                ? null
                : () => openEdooPath(context, ev.href!, ev.title),
          ),
        ],
        const SizedBox(height: 24),
        Center(child: Text('Žádné hodiny', style: muted)),
      ],
    );
  }
}

class _GridSkeleton extends StatelessWidget {
  const _GridSkeleton();

  @override
  Widget build(BuildContext context) => Skeleton(
    child: ListView(
      padding: const EdgeInsets.all(12),
      physics: const NeverScrollableScrollPhysics(),
      children: [
        for (var r = 0; r < 5; r++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                const SkeletonBox(width: 36, height: 56),
                for (var c = 0; c < 6; c++)
                  const Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(left: 6),
                      child: SkeletonBox(height: 56),
                    ),
                  ),
              ],
            ),
          ),
      ],
    ),
  );
}

/// Rozdělí hodiny dne do „pruhů“ tak, aby se v jednom pruhu nepřekrývaly
/// (souběžné hodiny skupin jsou pod sebou jako na webu).
List<List<Lesson>> _lanes(List<Lesson> lessons) {
  final lanes = <List<Lesson>>[];
  for (final l in lessons) {
    final lane = lanes.firstWhere(
      (ln) => ln.every(
        (o) => l.period >= o.period + o.span || o.period >= l.period + l.span,
      ),
      orElse: () {
        final n = <Lesson>[];
        lanes.add(n);
        return n;
      },
    );
    lane.add(l);
  }
  return lanes;
}

class _WeekGrid extends StatelessWidget {
  const _WeekGrid({required this.week});
  final TimetableWeek week;

  static const _labelW = 46.0;
  static const _rowH = 62.0;

  @override
  Widget build(BuildContext context) {
    final e = context.edoo;
    final periods = week.periods;
    final today = DateTime.now();
    return LayoutBuilder(
      builder: (context, box) {
        final colW = ((box.maxWidth - _labelW - 16) / periods.length).clamp(
          84.0,
          220.0,
        );
        final width = _labelW + colW * periods.length + 16;
        final grid = Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const SizedBox(width: _labelW),
                  for (final p in periods)
                    SizedBox(
                      width: colW,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(4, 2, 4, 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${p.number}.',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            Text(
                              '${p.start}–${p.end}',
                              style: TextStyle(fontSize: 12, color: e.muted),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              for (final d in week.days)
                _dayRow(context, d, colW, _sameDay(d, today)),
            ],
          ),
        );
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(width: width, child: grid),
          ),
        );
      },
    );
  }

  Widget _dayRow(BuildContext context, DateTime d, double colW, bool today) {
    final e = context.edoo;
    final lessons = week.lessons.where((l) => _sameDay(l.day, d)).toList()
      ..sort((a, b) => a.period.compareTo(b.period));
    final lanes = _lanes(lessons);
    if (lanes.isEmpty) lanes.add([]);
    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: e.cardBorder)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: _WeekGrid._labelW,
            child: Padding(
              padding: const EdgeInsets.only(top: 6, left: 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _dayNames[d.weekday - 1],
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: today ? FontWeight.w700 : FontWeight.w500,
                      color: today ? e.accent : null,
                    ),
                  ),
                  Text(
                    _dm(d),
                    style: TextStyle(
                      fontSize: 11,
                      color: today ? e.accent : e.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final ev in week.events.where((x) => _sameDay(x.day, d)))
                SizedBox(
                  width: colW * week.periods.length,
                  child: EventStrip(
                    ev,
                    onTap: ev.href == null
                        ? null
                        : () => openEdooPath(context, ev.href!, ev.title),
                  ),
                ),
              for (final lane in lanes) _laneRow(lane, colW),
            ],
          ),
        ],
      ),
    );
  }

  Widget _laneRow(List<Lesson> lane, double colW) {
    final children = <Widget>[];
    var i = 0;
    while (i < week.periods.length) {
      final n = week.periods[i].number;
      final l = lane.where((l) => l.period == n).firstOrNull;
      if (l != null) {
        final span = l.span.clamp(1, week.periods.length - i);
        children.add(
          SizedBox(
            width: colW * span,
            height: _WeekGrid._rowH,
            child: _Tile(l),
          ),
        );
        i += span;
      } else {
        children.add(SizedBox(width: colW, height: _WeekGrid._rowH));
        i++;
      }
    }
    return Row(children: children);
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.l);
  final Lesson l;

  @override
  Widget build(BuildContext context) {
    final e = context.edoo;
    final small = TextStyle(fontSize: 11, color: e.muted);
    final struck = small.copyWith(decoration: TextDecoration.lineThrough);
    final orange = small.copyWith(color: e.changed);
    final border = l.changed || l.cancelled ? e.changed : e.cardBorder;
    return Padding(
      padding: const EdgeInsets.all(2),
      child: Material(
        color: e.lessonTile,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(7),
          side: BorderSide(color: border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => showLessonSheet(context, l),
          child: Stack(
            children: [
              Positioned.fill(
                // Se štítkem nahoře předmět o kus níž, ať se nepřekrývají.
                top: l.badges.isNotEmpty ? 13 : 0,
                bottom: 14,
                child: Center(
                  child: l.cancelled
                      ? FittedBox(
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: '${l.cancelReason ?? 'Zrušeno'} ',
                                  style: TextStyle(
                                    color: e.cancelled,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                  ),
                                ),
                                TextSpan(
                                  text: l.subject,
                                  style: const TextStyle(
                                    decoration: TextDecoration.lineThrough,
                                    fontSize: 15,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : Text(
                          l.subject,
                          maxLines: 1,
                          overflow: TextOverflow.fade,
                          softWrap: false,
                          style: const TextStyle(fontSize: 22),
                        ),
                ),
              ),
              if (!l.cancelled)
                Positioned(
                  left: 5,
                  right: 5,
                  bottom: 3,
                  child: Row(
                    children: [
                      Flexible(
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: l.teacher ?? '',
                                style: l.originalTeacher != null
                                    ? orange
                                    : small,
                              ),
                              if (l.originalTeacher != null)
                                TextSpan(
                                  text: ' ${l.originalTeacher}',
                                  style: struck,
                                ),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 4),
                      // Úzká dlaždice: učebna se zkrátí (…), nepřeteče.
                      Flexible(
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: l.room ?? '',
                                style: l.originalRoom != null ? orange : small,
                              ),
                              if (l.originalRoom != null)
                                TextSpan(
                                  text: ' ${l.originalRoom}',
                                  style: struck,
                                ),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.end,
                        ),
                      ),
                    ],
                  ),
                ),
              if (l.badges.isNotEmpty)
                Positioned(
                  top: 2,
                  right: 2,
                  left: 24,
                  child: Align(
                    alignment: Alignment.topRight,
                    child: LessonBadge(l.badges.first, small: true),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DayList extends StatelessWidget {
  const _DayList({required this.week, required this.day, required this.onDay});
  final TimetableWeek week;
  final int day;
  final ValueChanged<int> onDay;

  @override
  Widget build(BuildContext context) {
    final e = context.edoo;
    final days = week.days;
    final sel = day.clamp(0, days.length - 1);
    final d = days[sel];
    final lessons = week.lessons.where((l) => _sameDay(l.day, d)).toList()
      ..sort((a, b) => a.period.compareTo(b.period));
    Period? periodOf(Lesson l) =>
        week.periods.where((p) => p.number == l.period).firstOrNull;
    final today = DateTime.now();

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
      children: [
        Row(
          children: [
            for (var i = 0; i < days.length; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: ChoiceChip(
                    showCheckmark: false,
                    selected: i == sel,
                    onSelected: (_) => onDay(i),
                    label: SizedBox(
                      width: double.infinity,
                      child: Column(
                        children: [
                          Text(
                            _dayNames[days[i].weekday - 1],
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: _sameDay(days[i], today) ? e.accent : null,
                            ),
                          ),
                          Text(
                            _dm(days[i]),
                            style: const TextStyle(fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        for (final ev in week.events.where((x) => _sameDay(x.day, d)))
          EventStrip(
            ev,
            onTap: ev.href == null
                ? null
                : () => openEdooPath(context, ev.href!, ev.title),
          ),
        if (lessons.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 40),
            child: Center(
              child: Text('Žádné hodiny', style: TextStyle(color: e.muted)),
            ),
          ),
        for (final l in lessons)
          Card(
            margin: const EdgeInsets.symmetric(vertical: 4),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: BorderSide(
                color: l.changed || l.cancelled ? e.changed : e.cardBorder,
              ),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => showLessonSheet(context, l),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  children: [
                    SizedBox(
                      width: 58,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${l.period}.',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (periodOf(l) != null)
                            Text(
                              periodOf(l)!.start,
                              style: TextStyle(fontSize: 12, color: e.muted),
                            ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              if (l.cancelled)
                                Text(
                                  '${l.cancelReason ?? 'Zrušeno'} ',
                                  style: TextStyle(
                                    color: e.cancelled,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 17,
                                  ),
                                ),
                              Text(
                                l.subject,
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                  decoration: l.cancelled
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                              ),
                              if (l.group != null) ...[
                                const SizedBox(width: 6),
                                Text(
                                  l.group!,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: e.muted,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (!l.cancelled)
                            Text.rich(
                              TextSpan(
                                style: TextStyle(fontSize: 13, color: e.muted),
                                children: [
                                  TextSpan(
                                    text: l.teacher ?? '',
                                    style: l.originalTeacher != null
                                        ? TextStyle(color: e.changed)
                                        : null,
                                  ),
                                  if (l.originalTeacher != null)
                                    TextSpan(
                                      text: ' ${l.originalTeacher}',
                                      style: const TextStyle(
                                        decoration: TextDecoration.lineThrough,
                                      ),
                                    ),
                                  if (l.room != null) ...[
                                    const TextSpan(text: '  ·  '),
                                    TextSpan(
                                      text: l.room,
                                      style: l.originalRoom != null
                                          ? TextStyle(color: e.changed)
                                          : null,
                                    ),
                                    if (l.originalRoom != null)
                                      TextSpan(
                                        text: ' ${l.originalRoom}',
                                        style: const TextStyle(
                                          decoration:
                                              TextDecoration.lineThrough,
                                        ),
                                      ),
                                  ],
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (l.badges.isNotEmpty)
                      Flexible(child: LessonBadge(l.badges.first)),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
