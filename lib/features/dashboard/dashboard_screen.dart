import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/session/edoo_client.dart';
import '../../core/sync/cached_resource.dart';
import '../../ui/edoo_box.dart';
import '../../ui/fade_in.dart';
import '../../ui/skeleton.dart';
import '../../ui/status_message.dart';
import '../../ui/sync_bar.dart';
import '../inbox/inbox_models.dart';
import '../inbox/inbox_screen.dart' show actionError;
import '../shell/fallback_page.dart';
import '../shell/native_routes.dart';
import '../shell/tab_reselect.dart';
import '../timetable/timetable_models.dart';
import '../timetable/timetable_providers.dart';
import '../timetable/timetable_screen.dart' show WeekGrid;
import 'dashboard_cards.dart';
import 'dashboard_models.dart';
import 'dashboard_providers.dart';
import 'upcoming_day.dart';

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

  Future<void> _read(NewsItem n) =>
      _try(() => ref.read(dashboardActionsProvider).markRead(n));

  Future<void> _try(Future<void> Function() f) async {
    try {
      await f();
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

  /// Mřížka tohoto týdne; když už v něm nic není, příštího.
  Widget? _timetable() {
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
    final w = upcomingWeek(weeks, ref.watch(clockProvider)());
    return w == null
        ? null
        : EdooBox(
            child: SizedBox(
              width: double.infinity,
              child: WeekGrid(week: w, embedded: true),
            ),
          );
  }

  Future<void> _readAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Označit vše jako přečtené?'),
        content: const Text('I to, co se na Přehled nevešlo.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Zrušit'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Vše je přečtené'),
          ),
        ],
      ),
    );
    if (ok ?? false) {
      await _try(() => ref.read(dashboardActionsProvider).markAllRead());
    }
  }

  Widget _content(Dashboard d) {
    void inbox() => _section('/overview/updates', 'Schránka');
    final messages = d.unread.where((n) => n.kind == InboxKind.message).length;
    final unread = NewsBox(
      title: 'Nepřečtené',
      count: d.unreadCount,
      items: d.unread,
      emptyText: 'Vše je přečtené',
      onOpen: _openNews,
      onRead: _read,
      corner: Text(
        'Zprávy ($messages)',
        style: const TextStyle(fontSize: 13, color: Color(0xFF8A8D95)),
      ),
      links: [
        EdooLink('Přejít do schránky', onTap: inbox),
        if (d.unread.isNotEmpty) EdooLink('Vše je přečtené', onTap: _readAll),
      ],
    );
    final action = NewsBox(
      title: 'K vyřízení',
      count: d.requiresAction.length,
      items: d.requiresAction,
      emptyText: 'Vše je vyřízené',
      onOpen: (n) => openEdooPath(context, n.href, n.title),
      notice: d.actionUnknown
          ? FilledButton.tonal(
              onPressed: _web,
              child: const Text('Zobrazit na webu'),
            )
          : null,
    );
    Widget? grades(bool wide) => d.grades.isEmpty
        ? null
        : GradesStrip(
            grades: d.grades,
            linkRight: wide,
            onAll: () => _section('/evaluation/', 'Hodnocení'),
            onOpen: (g) => openEdooPath(context, g.href, g.code),
          );
    final trends = d.trends.isEmpty
        ? null
        : TrendsBox(
            values: d.trends,
            onTap: () => openEdooPath(
              context,
              '/evaluation/trends',
              'Trendy v prospěchu',
            ),
          );
    final attendance = d.attendance == null
        ? null
        : AttendanceBox(
            data: d.attendance!,
            onTap: () => openEdooPath(context, '/attendance/', 'Docházka'),
          );
    final achievements = d.achievements.isEmpty
        ? null
        : AchievementsBox(
            items: d.achievements,
            onAll: () => openEdooPath(context, '/achievements/', 'Odznaky'),
          );
    final timetable = _timetable();

    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 760;
        Widget pair(Widget a, Widget b, {double? right}) => IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: a),
              SizedBox(width: right == null ? 16 : 12),
              if (right == null)
                Expanded(child: b)
              else
                SizedBox(width: right, child: b),
            ],
          ),
        );
        final strip = grades(wide);
        final rows = <Widget?>[
          if (wide) pair(unread, action) else ...[unread, action],
          if (wide && strip != null && trends != null)
            pair(strip, trends, right: 150)
          else ...[
            strip,
            trends,
          ],
          timetable,
          attendance,
          achievements,
        ];
        return SingleChildScrollView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final r in rows.nonNulls)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: r,
                    ),
                ],
              ),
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
      body: SafeArea(
        bottom: false,
        child: Column(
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
      ),
    );
  }
}
