import 'dart:async';

import '../session/network_error.dart';
import 'cache_store.dart';
import 'fetch_queue.dart';

export '../session/network_error.dart' show isOfflineError;

class ResourceState<T> {
  const ResourceState({
    this.data,
    this.fetchedAt,
    this.refreshing = false,
    this.offline = false,
    this.error,
  });

  final T? data;
  final DateTime? fetchedAt;
  final bool refreshing;
  final bool offline;
  final Object? error;

  ResourceState<T> copyWith({
    T? data,
    DateTime? fetchedAt,
    bool? refreshing,
    bool? offline,
    Object? error,
    bool clearError = false,
  }) => ResourceState<T>(
    data: data ?? this.data,
    fetchedAt: fetchedAt ?? this.fetchedAt,
    refreshing: refreshing ?? this.refreshing,
    offline: offline ?? this.offline,
    error: clearError ? null : (error ?? this.error),
  );
}

/// Data okamžitě z cache, obnova na pozadí (stale-while-revalidate).
class CachedResource<T> {
  CachedResource({
    required this.key,
    required this.cache,
    required this.queue,
    required this.fetch,
    required this.toJson,
    required this.fromJson,
    this.maxAge = const Duration(minutes: 5),
    this.stateful = false,
  });

  final String key;
  final CacheStore cache;
  final FetchQueue queue;
  final Future<T> Function() fetch;
  final Object? Function(T) toJson;
  final T Function(Object?) fromJson;
  final Duration maxAge;
  final bool stateful;

  final _controller = StreamController<ResourceState<T>>.broadcast();
  ResourceState<T>? _state;
  Future<void>? _loading;
  Future<void>? _inFlight;

  ResourceState<T> get state => _state ?? const ResourceState();

  Stream<ResourceState<T>> watch() async* {
    await _ensureLoaded();
    final stream = _controller.stream;
    final needs = _isStale(maxAge);
    if (needs) _emit(state.copyWith(refreshing: true));
    yield state;
    if (needs) unawaited(refresh(force: true, priority: Priority.user));
    yield* stream;
  }

  /// Po neúspěšné obnově se zkouší znovu bez ohledu na stáří dat.
  bool _isStale(Duration maxAge) =>
      state.fetchedAt == null ||
      state.offline ||
      state.error != null ||
      DateTime.now().difference(state.fetchedAt!) >= maxAge;

  Future<void> _ensureLoaded() => _loading ??= () async {
    final e = await cache.read(key);
    _state = const ResourceState();
    if (e == null) return;
    try {
      _state = ResourceState<T>(data: fromJson(e.json), fetchedAt: e.fetchedAt);
    } catch (_) {
      // Data uložila jiná verze aplikace → stáhnou se znovu.
    }
  }();

  void _emit(ResourceState<T> s) {
    _state = s;
    _controller.add(s);
  }

  /// Čerstvá hodnota získaná jinou cestou (např. jako vedlejší produkt
  /// jiného požadavku) – uloží ji a pošle odběratelům.
  Future<void> put(T v) async {
    await _ensureLoaded();
    _emit(ResourceState<T>(data: v, fetchedAt: DateTime.now()));
    await cache.write(key, toJson(v));
  }

  int _edits = 0;

  /// Data na serveru se právě změnila; probíhající stažení je zastaralé.
  void touch() => _edits++;

  /// Místní úprava zobrazených dat (např. archivace): projeví se hned,
  /// stáří dat zůstává. Bez dat nic nedělá.
  void update(T Function(T data) change) {
    final d = state.data;
    if (d == null) return;
    touch();
    final next = change(d);
    _emit(state.copyWith(data: next));
    cache
        .write(key, toJson(next), fetchedAt: state.fetchedAt)
        .catchError((Object _) {}); // příště se stáhne znovu
  }

  Future<void> refresh({
    bool force = false,
    Priority priority = Priority.user,
    Duration? maxAge,
  }) async {
    await _ensureLoaded();
    if (!force && !_isStale(maxAge ?? this.maxAge)) return;
    return _inFlight ??= _doRefresh(priority)
        .whenComplete(() => _inFlight = null);
  }

  Future<void> _doRefresh(Priority priority) async {
    if (!state.refreshing) _emit(state.copyWith(refreshing: true));
    try {
      late T v;
      for (var i = 0; i < 3; i++) {
        final before = _edits;
        v = await queue.run(fetch, stateful: stateful, priority: priority);
        if (before == _edits) break; // jinak mezitím změna → stáhnout znovu
      }
      _emit(ResourceState<T>(data: v, fetchedAt: DateTime.now()));
      try {
        await cache.write(key, toJson(v));
      } catch (_) {
        // Plný disk apod.: data jsou aspoň v paměti.
      }
    } catch (e) {
      _emit(
        ResourceState<T>(
          data: state.data,
          fetchedAt: state.fetchedAt,
          offline: isOfflineError(e),
          error: isOfflineError(e) ? null : e,
        ),
      );
    }
  }
}
