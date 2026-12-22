import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/session/edoo_client.dart';
import '../../core/sync/cached_resource.dart';
import '../../ui/fade_in.dart';
import '../../ui/skeleton.dart';
import '../../ui/status_message.dart';
import '../../ui/sync_bar.dart';
import '../inbox/inbox_screen.dart' show actionError;
import '../shell/fallback_page.dart';
import '../shell/native_routes.dart';
import '../shell/tab_reselect.dart';
import '../timetable/timetable_models.dart';
import '../timetable/timetable_providers.dart';
import 'dashboard_cards.dart';
import 'dashboard_models.dart';
import 'dashboard_providers.dart';
import 'upcoming_day.dart';

const _dayNames = [
  'pondělí', 'úterý', 'středa', 'čtvrtek', 'pátek', 'sobota', 'neděle', //
];

/// Přehled: nepřečtené, k vyřízení, známky, rozvrh dne, docházka, odznaky.
class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  final _scroll = ScrollController();
  ValueListenable<int>? _reselect;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final r = TabReselect.of(context);
    if (r != _reselect) {
      _reselect?.removeListener(_top);
      _reselect = r?..addListener(_top);
    }
  }

  @override
  void dispose() {
    _reselect?.removeListener(_top);
    _scroll.dispose();
    super.dispose();
  }

  void _top() {
    if (_scroll.hasClients) {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  /// Sekce, která má vlastní záložku, se otevře v ní.
  void _section(String path, String title) {
    if (!(TabSwitcher.of(context)?.call(path) ?? false)) {
      openEdooPath(context, path, title);
    }
  }

  void _openNews(NewsItem n) {
    ref.read(dashboardActionsProvider).hide(n);
    openEdooPath(context, n.href, n.title);
  }

  Future<void> _read(NewsItem n) async {
    try {
      await ref.read(dashboardActionsProvider).markRead(n);
    } catch (e) {
      if (!mounted) return;
      if (e is SessionExpiredException) {
        ref.read(sessionExpiredProvider.notifier).set(true);
      }
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(actionError(e))));
    }
  }

  void _web() => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => const FallbackPage(
        path: '/',
        title: 'Hlavní panel',
        showAppBar: true,
      ),
    ),
  );

  Widget? _dayCard() {
    final today = ref.watch(todayProvider);
    final monday = DateTime(
      today.year,
      today.month,
      today.day - (today.weekday - 1),
    );
    final weeks = <TimetableWeek>[
      for (final i in [0, 1])
        ?ref
            .watch(
              timetableWeekProvider(
                DateTime(monday.year, monday.month, monday.day + 7 * i),
              ),
            )
            .value
            ?.data,
    ];
    final d = upcomingDay(weeks, ref.watch(clockProvider)());
    if (d == null) return null;
    final diff = DateTime.utc(
      d.day.year,
      d.day.month,
      d.day.day,
    ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
    final when = switch (diff) {
      0 => 'dnes',
      1 => 'zítra',
      _ => '${_dayNames[d.day.weekday - 1]} ${d.day.day}. ${d.day.month}.',
    };
    return DashCard(
      title: 'Rozvrh $when',
      onOpen: () => _section('/timetable/', 'Rozvrh'),
      child: DayLessons(
        day: d,
        onEvent: (e) => openEdooPath(context, e.href!, e.title),
      ),
    );
  }

  Widget _content(Dashboard d) {
    final unread = DashCard(
      title: 'Nepřečtené',
      badge: d.unreadCount,
      onOpen: () => _section('/overview/updates', 'Schránka'),
      child: NewsList(
        items: d.unread,
        emptyText: 'Vše je přečtené',
        onOpen: _openNews,
        onRead: _read,
      ),
    );
    final action = DashCard(
      title: 'K vyřízení',
      badge: d.requiresAction.length,
      child: NewsList(
        items: d.requiresAction,
        emptyText: 'Vše je vyřízené',
        onOpen: (n) => openEdooPath(context, n.href, n.title),
        footer: d.actionUnknown
            ? FilledButton.tonal(
                onPressed: _web,
                child: const Text('Zobrazit na webu'),
              )
            : null,
      ),
    );
    final grades = d.grades.isEmpty
        ? null
        : DashCard(
            title: 'Poslední známky',
            onOpen: () => _section('/evaluation/', 'Hodnocení'),
            child: GradesStrip(
              grades: d.grades,
              onOpen: (g) => openEdooPath(context, g.href, g.code),
            ),
          );
    final trends = d.trends.isEmpty
        ? null
        : DashCard(
            title: 'Trendy v prospěchu',
            onOpen: () => openEdooPath(
              context,
              '/evaluation/trends',
              'Trendy v prospěchu',
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
              child: TrendBars(values: d.trends),
            ),
          );
    final attendance = d.attendance == null
        ? null
        : DashCard(
            title: 'Docházka',
            onOpen: () => openEdooPath(context, '/attendance/', 'Docházka'),
            child: AttendanceView(data: d.attendance!),
          );
    final achievements = d.achievements.isEmpty
        ? null
        : DashCard(
            title: 'Odznaky',
            onOpen: () => openEdooPath(context, '/achievements/', 'Odznaky'),
            child: AchievementsView(items: d.achievements),
          );
    final day = _dayCard();

    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 700;
        Widget column(List<Widget?> cards) => Column(
          children: [
            for (final c in cards.nonNulls)
              Padding(padding: const EdgeInsets.only(bottom: 12), child: c),
          ],
        );
        return SingleChildScrollView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              child: wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: column([unread, grades, day])),
                        const SizedBox(width: 12),
                        Expanded(
                          child: column([
                            action,
                            trends,
                            attendance,
                            achievements,
                          ]),
                        ),
                      ],
                    )
                  : column([
                      unread,
                      action,
                      grades,
                      day,
                      attendance,
                      trends,
                      achievements,
                    ]),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final res = ref.watch(dashboardResourceProvider);
    ref.listen(pageRefreshProvider, (_, _) => res.refresh());
    final st = ref.watch(dashboardProvider).value;
    final d = st?.data;
    if (d == null && st?.error is FormatException) {
      return const FallbackPage(path: '/', title: 'Přehled');
    }
    final failed =
        d == null &&
        st != null &&
        !st.refreshing &&
        (st.offline || st.error != null);
    return Scaffold(
      appBar: AppBar(title: const Text('Přehled')),
      body: Column(
        children: [
          SyncBar(state: st as ResourceState<Object?>?),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => res.refresh(force: true),
              child: FadeIn(
                key: ValueKey(d == null),
                child: d != null
                    ? _content(d)
                    : failed
                    ? LoadFailed(
                        state: st,
                        errorText: 'Přehled se nepodařilo načíst',
                        onRetry: () => res.refresh(force: true),
                      )
                    : Skeleton(
                        child: ListView(
                          physics: const NeverScrollableScrollPhysics(),
                          padding: const EdgeInsets.all(12),
                          children: [
                            for (var i = 0; i < 4; i++)
                              const Padding(
                                padding: EdgeInsets.only(bottom: 12),
                                child: SkeletonBox(height: 120, radius: 8),
                              ),
                          ],
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
