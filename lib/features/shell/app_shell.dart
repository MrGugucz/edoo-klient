import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../update/update_banner.dart';
import 'fallback_page.dart';
import 'more_screen.dart';
import 'native_routes.dart';
import 'tab_reselect.dart';

class _Tab {
  const _Tab(this.label, this.icon, this.selectedIcon, this.path);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final String? path; // null = Více
}

const _tabs = [
  _Tab('Přehled', Icons.dashboard_outlined, Icons.dashboard, '/'),
  _Tab(
    'Rozvrh',
    Icons.calendar_view_week_outlined,
    Icons.calendar_view_week,
    '/timetable/',
  ),
  _Tab('Hodnocení', Icons.grade_outlined, Icons.grade, '/evaluation/'),
  _Tab('Schránka', Icons.inbox_outlined, Icons.inbox, '/overview/updates'),
  _Tab('Více', Icons.menu, Icons.menu_open, null),
];

/// Hlavní kostra: spodní lišta s 5 záložkami. Záložky se vytvoří až při
/// první návštěvě a pak zůstávají naživu (IndexedStack) – přepnutí je okamžité.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  int _index = 0;
  final _visited = <int>{0};
  final _navKeys = List.generate(
    _tabs.length,
    (_) => GlobalKey<NavigatorState>(),
  );
  final _reselect = List.generate(_tabs.length, (_) => ValueNotifier(0));

  @override
  void dispose() {
    for (final n in _reselect) {
      n.dispose();
    }
    super.dispose();
  }

  Widget _page(int i) {
    final t = _tabs[i];
    if (t.path == null) return const MoreScreen();
    final native = nativeRouteFor(t.path!);
    return native?.call(t.path!, t.label) ??
        FallbackPage(path: t.path!, title: t.label);
  }

  Widget _tab(int i) {
    if (!_visited.contains(i)) return const SizedBox.shrink();
    // Každá záložka má vlastní navigaci (Více → podstránka nechá lištu vidět).
    return TabReselect(
      notifier: _reselect[i],
      child: Navigator(
        key: _navKeys[i],
        onGenerateRoute: (_) => MaterialPageRoute(builder: (_) => _page(i)),
      ),
    );
  }

  bool _selectPath(String path) {
    final i = _tabs.indexWhere((t) => t.path == path);
    if (i < 0) return false;
    if (i != _index) _select(i);
    return true;
  }

  void _select(int i) {
    if (i == _index) {
      // Znovu klepnuto: nejdřív zavřít podstránky, jinak vrátit obrazovku
      // záložky na začátek (web na výchozí adresu / nahoru).
      final nav = _navKeys[i].currentState;
      if (nav != null && nav.canPop()) {
        nav.popUntil((r) => r.isFirst);
      } else {
        _reselect[i].value++;
      }
      return;
    }
    setState(() {
      _index = i;
      _visited.add(i);
    });
    // Otevřené obrazovky si obnoví data, pokud zestárla.
    ref.read(pageRefreshProvider.notifier).bump();
  }

  @override
  Widget build(BuildContext context) {
    return TabSwitcher(select: _selectPath, child: _shell(context));
  }

  Widget _shell(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final nav = _navKeys[_index].currentState;
        if (nav != null && await nav.maybePop()) return;
        if (_index != 0) setState(() => _index = 0);
      },
      child: Scaffold(
        body: Stack(
          children: [
            for (var i = 0; i < _tabs.length; i++)
              Offstage(
                offstage: i != _index,
                // Bez TickerMode: webview na Windows se po vypnutí tickeru
                // už nepřekreslí (bílá plocha po návratu na záložku).
                child: AnimatedSlide(
                  offset: i == _index ? Offset.zero : const Offset(0, 0.02),
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  child: AnimatedOpacity(
                    opacity: i == _index ? 1 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: _tab(i),
                  ),
                ),
              ),
          ],
        ),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const UpdateBanner(),
            NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: _select,
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              destinations: [
                for (final t in _tabs)
                  NavigationDestination(
                    icon: Icon(t.icon),
                    selectedIcon: Icon(t.selectedIcon),
                    label: t.label,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
