import 'dart:async';

import '../../core/session/edoo_client.dart';
import '../../core/sync/cache_store.dart';
import '../../core/sync/cached_resource.dart';
import '../../core/sync/fetch_queue.dart';
import 'timetable_models.dart';
import 'timetable_parser.dart';

const _resetPath = '/timetable/?do=familyTimetable-resetFilter';
String _changePath(int days) =>
    '/timetable/?familyTimetable-value=$days&do=familyTimetable-changeFilter';

DateTime _date(DateTime d) => DateTime(d.year, d.month, d.day);
int _dayNumber(DateTime d) =>
    DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000;
String _iso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Rozvrh po týdnech. Edookit si vybraný týden pamatuje na serveru a posouvá
/// ho relativně (`familyTimetable-value=±dny`), proto všechny požadavky jdou
/// přes sériovou (stavovou) frontu a repozitář si pamatuje, který týden
/// server právě ukazuje. Neznámý stav (start aplikace, nečekaná odpověď)
/// = nejdřív reset na aktuální týden.
class TimetableRepository {
  TimetableRepository(
    this._client,
    this._queue,
    this._cache, {
    DateTime Function()? now,
    this.idleReset = const Duration(seconds: 30),
  }) : _now = now ?? DateTime.now;

  final EdooClient _client;
  final FetchQueue _queue;
  final CacheStore _cache;
  final DateTime Function() _now;

  /// Po této době nečinnosti se filtr na serveru vrátí na aktuální týden
  /// (aby web i jiné klienty ukazovaly to, co čekají). null = vypnuto.
  final Duration? idleReset;

  /// Pondělí týdne, který server právě ukazuje; null = neznámé.
  DateTime? _serverMonday;
  final _resources = <String, CachedResource<TimetableWeek>>{};
  Timer? _idleTimer;

  DateTime get currentMonday {
    final d = _date(_now());
    return DateTime(d.year, d.month, d.day - (d.weekday - 1));
  }

  DateTime mondayFor(int offset) {
    final m = currentMonday;
    return DateTime(m.year, m.month, m.day + offset * 7);
  }

  /// Zvýšit při změně parseru/modelu – stará data v cache se pak nepoužijí.
  static const cacheVersion = 2;

  static String cacheKey(DateTime monday) =>
      'timetable:v$cacheVersion:${_iso(monday)}';

  CachedResource<TimetableWeek> _resource(DateTime monday) {
    final key = cacheKey(monday);
    return _resources.putIfAbsent(
      key,
      () => CachedResource<TimetableWeek>(
        key: key,
        cache: _cache,
        queue: _queue,
        stateful: true,
        maxAge: const Duration(minutes: 15),
        fetch: () => _load(monday),
        toJson: (w) => w.toJson(),
        fromJson: (j) =>
            TimetableWeek.fromJson((j! as Map).cast<String, dynamic>()),
      ),
    );
  }

  Stream<ResourceState<TimetableWeek>> watchWeek(int offset) =>
      _resource(mondayFor(offset)).watch();

  Future<void> fetchWeek(
    int offset, {
    Priority priority = Priority.user,
    bool force = false,
  }) async {
    await _resource(mondayFor(offset))
        .refresh(force: force, priority: priority);
    if (priority == Priority.user) _scheduleIdleReset();
  }

  /// Postupně načte týdny (přeskočí mladší než [maxAge]) a nakonec vrátí
  /// filtr serveru na aktuální týden – i když něco selže. Mezi staženými
  /// týdny čeká [pause]. Vrací false, když skončilo dřív (offline, zastaveno
  /// přes [keepGoing], opakované chyby).
  Future<bool> preloadWeeks(
    List<int> offsets, {
    Future<bool> Function()? keepGoing,
    Duration pause = Duration.zero,
    Duration? maxAge,
  }) async {
    var offline = false;
    var failures = 0;
    try {
      for (final o in offsets) {
        if (keepGoing != null && !await keepGoing()) return false;
        final r = _resource(mondayFor(o));
        final started = DateTime.now();
        await r.refresh(priority: Priority.background, maxAge: maxAge);
        if (r.state.offline) {
          offline = true;
          return false;
        }
        failures = r.state.error == null ? 0 : failures + 1;
        if (failures >= 2) return false;
        // Z cache se nic nestahovalo → není na co čekat.
        final downloaded = !(r.state.fetchedAt ?? started).isBefore(started);
        if (pause > Duration.zero && downloaded) {
          await Future<void>.delayed(pause);
        }
      }
      return true;
    } finally {
      if (!offline) await _resetIfShifted(Priority.background);
    }
  }

  void _scheduleIdleReset() {
    final d = idleReset;
    if (d == null) return;
    _idleTimer?.cancel();
    _idleTimer = Timer(d, () => _resetIfShifted(Priority.background));
  }

  Future<void> _resetIfShifted(Priority p) async {
    if (_serverMonday == currentMonday) return;
    try {
      await _queue.run(
        () async {
          if (_serverMonday != currentMonday) await _reset();
        },
        stateful: true,
        priority: p,
      );
    } catch (_) {
      // Reset je jen úklid; při chybě zůstane stav neznámý (null).
    }
  }

  /// Reset filtru. Odpověď je rovnou aktuální týden – uloží se zadarmo
  /// (kromě případu, kdy se právě ten týden načítá: uloží ho volající).
  Future<TimetableWeek> _reset({DateTime? loading}) async {
    _serverMonday = null;
    final w = parseTimetableWeek(
      await _client.getHtml(_resetPath),
      expectedMonday: currentMonday,
    );
    _serverMonday = w.monday;
    if (w.monday != loading) await _resource(w.monday).put(w);
    return w;
  }

  /// Běží uvnitř stavové úlohy fronty.
  Future<TimetableWeek> _load(DateTime target) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      if (_serverMonday == null) {
        final w = await _reset(loading: target);
        if (w.monday == target) return w;
      }
      final delta = _dayNumber(target) - _dayNumber(_serverMonday!);
      final html = await _client.getHtml(
        delta == 0 ? '/timetable/' : _changePath(delta),
      );
      final w = parseTimetableWeek(html, expectedMonday: target);
      if (w.monday == target) {
        _serverMonday = target;
        return w;
      }
      _serverMonday = null; // server ukazuje něco jiného → znovu od resetu
    }
    throw StateError('Server nevrátil týden od ${_iso(target)}');
  }

  void dispose() => _idleTimer?.cancel();
}
