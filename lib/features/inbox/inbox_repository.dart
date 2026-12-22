import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/session/edoo_client.dart';
import '../../core/sync/cache_store.dart';
import '../../core/sync/cached_resource.dart';
import '../../core/sync/fetch_queue.dart';
import 'inbox_models.dart';
import 'inbox_parser.dart';

enum InboxBox {
  received('/overview/updates'),
  sent('/overview/sent'),
  archive('/overview/archive');

  const InboxBox(this.path);
  final String path;
}

/// Schránka a akce s ní. Akce se projeví hned; když ji server neprovede,
/// vrátí se původní stav. Na server jde každá právě jednou.
class InboxRepository {
  InboxRepository(
    this._client,
    this._queue,
    this._cache, {
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final EdooClient _client;
  final FetchQueue _queue;
  final CacheStore _cache;
  final DateTime Function() _now;

  Future<void> _tail = Future.value();

  /// Akce jdou na server po jedné v pořadí, jak je uživatel udělal –
  /// „Vrátit zpět“ nesmí předběhnout archivaci.
  Future<void> _act(String url) {
    final f = _tail.then((_) => _client.act(url)).then((_) {
      received.touch();
    });
    _tail = f.then((_) {}, onError: (_) {});
    return f;
  }

  late final _boxes = {
    for (final b in InboxBox.values)
      b: CachedResource<List<InboxItem>>(
        key: 'inbox:v1:${b.name}',
        cache: _cache,
        queue: _queue,
        maxAge: const Duration(minutes: 5),
        fetch: () async => [
          for (final i in parseInbox(await _client.getHtml(b.path)))
            // Seznam stažený těsně před archivací ji nesmí vrátit zpátky.
            if (b != InboxBox.received || !_hidden(i.key)) i,
        ],
        toJson: (l) => [for (final i in l) i.toJson()],
        fromJson: (j) => [
          for (final i in j! as List) InboxItem.fromJson((i as Map).cast()),
        ],
      ),
  };

  CachedResource<List<InboxItem>> box(InboxBox b) => _boxes[b]!;
  CachedResource<List<InboxItem>> get received => box(InboxBox.received);

  /// Archivované položky a kdy to server potvrdil (null = zatím ne). Web
  /// píše, že se archivace projeví „až za chvíli“, tak se chvíli skrývají.
  final _archived = <String, DateTime?>{};

  bool _hidden(String key) {
    if (!_archived.containsKey(key)) return false;
    final at = _archived[key];
    if (at == null || _now().difference(at) < const Duration(minutes: 2)) {
      return true;
    }
    _archived.remove(key);
    return false;
  }

  void _update(List<InboxItem> Function(List<InboxItem>) change) =>
      received.update((l) => change([...l]));

  String _action(InboxItem i, String name) =>
      '/overview/updates?updates-objectId=${i.objectId}'
      '&updates-objectTable=${i.objectTable}&do=updates-$name';

  void _remove(InboxItem i) =>
      _update((l) => l..removeWhere((x) => x.key == i.key));

  /// Vrátí položku mezi ostatní podle data (web řadí od nejnovější).
  void _insert(InboxItem i) => _update((l) {
    if (l.any((x) => x.key == i.key)) return l;
    final at = i.createdAt;
    final pos = at == null
        ? l.length
        : l.indexWhere((x) => x.createdAt?.isBefore(at) ?? true);
    return l..insert(pos < 0 ? l.length : pos, i);
  });

  void _replace(InboxItem i) =>
      _update((l) => [for (final x in l) x.key == i.key ? i : x]);

  Future<void> archiveItem(InboxItem i) async {
    final before = received.state.data;
    final index = before?.indexWhere((x) => x.key == i.key) ?? -1;
    _archived[i.key] = null;
    _remove(i);
    try {
      await _act(_action(i, 'archive'));
      if (_archived.containsKey(i.key)) _archived[i.key] = _now();
    } catch (_) {
      _archived.remove(i.key);
      _update((l) {
        if (l.any((x) => x.key == i.key)) return l;
        return l..insert(index.clamp(0, l.length), i);
      });
      rethrow;
    }
  }

  Future<void> unarchive(InboxItem i) async {
    _archived.remove(i.key);
    _insert(i);
    try {
      await _act(_action(i, 'unarchive'));
    } catch (_) {
      _archived[i.key] = _now();
      _remove(i);
      rethrow;
    }
  }

  Future<void> star(InboxItem i, bool on) async {
    _replace(i.copyWith(starred: on));
    try {
      await _act(_action(i, on ? 'star' : 'unstar'));
    } catch (_) {
      _replace(i);
      rethrow;
    }
  }

  Future<void> markAllRead() async {
    final before = received.state.data ?? const [];
    final unread = {
      for (final i in before)
        if (i.unread) i.key,
    };
    _update((l) => [for (final x in l) x.copyWith(unread: false)]);
    try {
      await _act('/overview/updates?do=updates-markAllAsRead');
    } catch (_) {
      _update(
        (l) => [
          for (final x in l)
            unread.contains(x.key) ? x.copyWith(unread: true) : x,
        ],
      );
      rethrow;
    }
  }

  /// Otevření detailu označí položku jako přečtenou i na webu.
  void markReadLocally(String href) => _update(
    (l) => [for (final x in l) x.href == href ? x.copyWith(unread: false) : x],
  );
}

final inboxRepositoryProvider = Provider<InboxRepository>(
  (ref) => InboxRepository(
    ref.watch(edooClientProvider),
    ref.watch(fetchQueueProvider),
    ref.watch(cacheStoreProvider),
  ),
);

final inboxProvider =
    StreamProvider.family<ResourceState<List<InboxItem>>, InboxBox>(
      (ref, box) => ref.watch(inboxRepositoryProvider).box(box).watch(),
    );
