import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';

import 'cache_store.dart';
import 'fetch_queue.dart';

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
  }) =>
      ResourceState<T>(
        data: data ?? this.data,
        fetchedAt: fetchedAt ?? this.fetchedAt,
        refreshing: refreshing ?? this.refreshing,
        offline: offline ?? this.offline,
        error: clearError ? null : (error ?? this.error),
      );
}

bool isOfflineError(Object e) =>
    e is SocketException ||
    (e is DioException &&
        (e.type == DioExceptionType.connectionError ||
            e.type == DioExceptionType.connectionTimeout ||
            e.error is SocketException));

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
    final needs = _isStale;
    if (needs) _emit(state.copyWith(refreshing: true));
    yield state;
    if (needs) unawaited(refresh(force: true, priority: Priority.user));
    yield* stream;
  }

  bool get _isStale =>
      _state?.fetchedAt == null ||
      DateTime.now().difference(_state!.fetchedAt!) >= maxAge;

  Future<void> _ensureLoaded() => _loading ??= () async {
        final e = await cache.read(key);
        _state = e == null
            ? const ResourceState()
            : ResourceState<T>(data: fromJson(e.json), fetchedAt: e.fetchedAt);
      }();

  void _emit(ResourceState<T> s) {
    _state = s;
    _controller.add(s);
  }

  /// Čerstvá hodnota získaná jinou cestou (např. jako vedlejší produkt
  /// jiného požadavku) – uloží ji a pošle odběratelům.
  Future<void> put(T v) async {
    await _ensureLoaded();
    await cache.write(key, toJson(v));
    _emit(ResourceState<T>(data: v, fetchedAt: DateTime.now()));
  }

  Future<void> refresh(
      {bool force = false, Priority priority = Priority.user}) async {
    await _ensureLoaded();
    if (!force && !_isStale) return;
    return _inFlight ??= _doRefresh(priority).whenComplete(() => _inFlight = null);
  }

  Future<void> _doRefresh(Priority priority) async {
    if (!state.refreshing) _emit(state.copyWith(refreshing: true));
    try {
      final v = await queue.run(fetch, stateful: stateful, priority: priority);
      await cache.write(key, toJson(v));
      _emit(ResourceState<T>(data: v, fetchedAt: DateTime.now()));
    } catch (e) {
      _emit(ResourceState<T>(
        data: state.data,
        fetchedAt: state.fetchedAt,
        offline: isOfflineError(e),
        error: isOfflineError(e) ? null : e,
      ));
    }
  }
}
