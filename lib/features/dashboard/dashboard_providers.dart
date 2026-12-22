import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/session/edoo_client.dart';
import '../../core/sync/cached_resource.dart';
import '../inbox/inbox_repository.dart';
import '../shell/menu_parser.dart';
import '../shell/menu_provider.dart';
import 'dashboard_models.dart';
import 'dashboard_parser.dart';

/// Přehled. Z téže stránky se rovnou uloží i menu.
final dashboardResourceProvider = Provider<CachedResource<Dashboard>>((ref) {
  final home = ref.watch(homePageProvider);
  final menu = ref.watch(menuResourceProvider);
  return CachedResource<Dashboard>(
    key: 'dashboard:v1',
    cache: ref.watch(cacheStoreProvider),
    queue: ref.watch(fetchQueueProvider),
    maxAge: const Duration(minutes: 5),
    fetch: () async {
      final source = await home();
      final items = parseMainMenu(source);
      if (items.isNotEmpty) await menu.put(items);
      return parseDashboard(source);
    },
    toJson: (d) => d.toJson(),
    fromJson: (j) => Dashboard.fromJson((j! as Map).cast()),
  );
});

final dashboardProvider = StreamProvider<ResourceState<Dashboard>>(
  (ref) => ref.watch(dashboardResourceProvider).watch(),
);

class DashboardActions {
  DashboardActions(this._client, this._res, this._inbox);
  final EdooClient _client;
  final CachedResource<Dashboard> _res;
  final InboxRepository _inbox;

  /// Označí položku jako přečtenou; při chybě ji vrátí na místo.
  Future<void> markRead(NewsItem item) async {
    final index = _res.state.data?.unread.indexOf(item) ?? -1;
    if (index < 0 || item.markReadHref == null) return;
    hide(item);
    try {
      await _client.act(item.markReadHref!);
    } catch (_) {
      _res.update((d) {
        if (d.unread.any((x) => x.href == item.href)) return d;
        final l = [...d.unread];
        return d.withUnread(
          l..insert(index.clamp(0, l.length), item),
          d.unreadCount + 1,
        );
      });
      rethrow;
    }
    _inbox.markReadLocally(item.href);
  }

  Future<void> markAllRead() async {
    final before = _res.state.data;
    _res.update((d) => d.withUnread(const [], 0));
    try {
      await _client.act('/?do=dashboard-whatsNew-markAllAsRead');
    } catch (_) {
      if (before != null) {
        _res.update((d) => d.withUnread(before.unread, before.unreadCount));
      }
      rethrow;
    }
    await _inbox.received.refresh(force: true);
  }

  /// Otevřený detail server označí sám, tady jen zmizí ze seznamu.
  void hide(NewsItem item) => _res.update((d) {
    final l = [
      for (final x in d.unread)
        if (x.href != item.href) x,
    ];
    final removed = d.unread.length - l.length;
    return d.withUnread(l, (d.unreadCount - removed).clamp(l.length, 1 << 30));
  });
}

final dashboardActionsProvider = Provider<DashboardActions>(
  (ref) => DashboardActions(
    ref.watch(edooClientProvider),
    ref.watch(dashboardResourceProvider),
    ref.watch(inboxRepositoryProvider),
  ),
);
