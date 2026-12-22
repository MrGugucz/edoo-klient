import 'dart:io';

import 'package:edoo_klient/core/session/cookie_vault.dart';
import 'package:edoo_klient/core/session/edoo_client.dart';
import 'package:edoo_klient/core/sync/cache_store.dart';
import 'package:edoo_klient/core/sync/fetch_queue.dart';
import 'package:edoo_klient/features/timetable/timetable_models.dart';
import 'package:edoo_klient/features/timetable/timetable_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures.dart';
import '../../support/memory_vault.dart';

const reset = '/timetable/?do=familyTimetable-resetFilter';
String change(int d) =>
    '/timetable/?familyTimetable-value=$d&do=familyTimetable-changeFilter';

const _dn = ['Po', 'Út', 'St', 'Čt', 'Pá'];

/// Minimální stránka rozvrhu s popisky dnů daného týdne.
String weekHtml(DateTime monday) =>
    '<html><body>${[for (var i = 0; i < 5; i++) '<div class="normalTextPrint">${_dn[i]}<br><span>'
          '${DateTime(monday.year, monday.month, monday.day + i).day}.&thinsp;'
          '${DateTime(monday.year, monday.month, monday.day + i).month}.</span></div>'].join()}</body></html>';

/// Falešný server se stavovým filtrem týdne (jako Edookit).
class FakeServer implements EdooClient {
  FakeServer({DateTime? start}) : shown = start ?? DateTime(2026, 12, 14);
  static final current = DateTime(2026, 12, 14);
  DateTime shown;
  final calls = <String>[];

  /// Kolik příštích posunů server „ignoruje“ (vrátí starý týden).
  int ignoreChanges = 0;
  bool offline = false;

  @override
  Future<String> getHtml(String p) async {
    calls.add(p);
    if (offline) throw const SocketException('bez sítě');
    if (p == reset) {
      shown = current;
    } else if (p.contains('changeFilter')) {
      final d = int.parse(RegExp(r'value=(-?\d+)').firstMatch(p)![1]!);
      if (ignoreChanges > 0) {
        ignoreChanges--;
      } else {
        shown = DateTime(shown.year, shown.month, shown.day + d);
      }
    } else if (p != '/timetable/') {
      throw StateError('neznámá cesta $p');
    }
    return shown == current ? fixture('timetable_week.html') : weekHtml(shown);
  }

  @override
  Future<void> download(Uri url, File target) => throw UnimplementedError();
  @override
  List<Duration> get retryDelays => const [];
  @override
  String get host => 'skola.edookit.net';
  @override
  CookieVault get vault => MemoryCookieVault();
  @override
  Future<String> postForm(String path, Map<String, String> fields) =>
      throw UnimplementedError();
  @override
  Future<void> extendSession() async {}
}

void main() {
  late Directory dir;
  late CacheStore cache;
  late FakeServer server;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('tt_repo');
    cache = CacheStore(dir);
    server = FakeServer();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  TimetableRepository repo() => TimetableRepository(
    server,
    FetchQueue(),
    cache,
    now: () => DateTime(2026, 12, 17, 10),
    idleReset: null,
  );

  test('aktuální pondělí podle dneška', () {
    expect(repo().currentMonday, DateTime(2026, 12, 14));
  });

  test('první načtení začne resetem filtru (stav serveru neznámý)', () async {
    final r = repo();
    await r.fetchWeek(0, force: true);
    expect(server.calls, [reset]);
    final e = await cache.read(
      TimetableRepository.cacheKey(DateTime(2026, 12, 14)),
    );
    expect(
      TimetableWeek.fromJson((e!.json as Map).cast()).lessons,
      hasLength(32),
    );
  });

  test('posuny jsou relativní k týdnu, který server právě ukazuje', () async {
    final r = repo();
    await r.fetchWeek(0, force: true);
    await r.fetchWeek(2, force: true);
    await r.fetchWeek(-1, force: true);
    expect(server.calls, [reset, change(14), change(-21)]);
    expect(
      await cache.read(TimetableRepository.cacheKey(DateTime(2026, 12, 28))),
      isNotNull,
    );
    expect(
      await cache.read(TimetableRepository.cacheKey(DateTime(2026, 12, 7))),
      isNotNull,
    );
  });

  test('obnova týdne, na kterém server už je, je bez posunu', () async {
    final r = repo();
    await r.fetchWeek(1, force: true);
    await r.fetchWeek(1, force: true);
    expect(server.calls, [reset, change(7), '/timetable/']);
  });

  test('přednačtení končí resetem na aktuální týden', () async {
    final r = repo();
    await r.preloadWeeks([1, -1]);
    expect(server.calls.last, reset);
    expect(server.shown, FakeServer.current);
    expect(
      await cache.read(TimetableRepository.cacheKey(DateTime(2026, 12, 21))),
      isNotNull,
    );
    expect(
      await cache.read(TimetableRepository.cacheKey(DateTime(2026, 12, 7))),
      isNotNull,
    );
  });

  test(
    'server vrátí jiný týden → reset a nový pokus, uloženo pod správný klíč',
    () async {
      final r = repo();
      await r.fetchWeek(0, force: true);
      server.ignoreChanges = 1;
      await r.fetchWeek(2, force: true);
      expect(server.calls, [reset, change(14), reset, change(14)]);
      final e = await cache.read(
        TimetableRepository.cacheKey(DateTime(2026, 12, 28)),
      );
      expect(
        TimetableWeek.fromJson((e!.json as Map).cast()).monday,
        DateTime(2026, 12, 28),
      );
    },
  );

  test(
    'po „zabití“ aplikace uprostřed přednačítání začne nový repozitář resetem',
    () async {
      server.shown = DateTime(2027, 1, 11); // filtr zůstal posunutý
      final r = repo();
      await r.fetchWeek(1, force: true);
      expect(server.calls.first, reset);
      final e = await cache.read(
        TimetableRepository.cacheKey(DateTime(2026, 12, 21)),
      );
      expect(
        TimetableWeek.fromJson((e!.json as Map).cast()).monday,
        DateTime(2026, 12, 21),
      );
    },
  );

  test('watchWeek dá data z cache a pak čerstvá', () async {
    final r = repo();
    final states = await r.watchWeek(r.currentMonday).take(2).toList();
    expect(states.first.data, isNull);
    expect(states.last.data!.lessons, hasLength(32));
  });

  test('přednačítání bez sítě skončí po prvním týdnu', () async {
    server.offline = true;
    expect(await repo().preloadWeeks([0, 1, 2, 3]), isFalse);
    expect(server.calls, [reset]);
  });

  test('přednačítání se dá zastavit a uklidí filtr na serveru', () async {
    var n = 0;
    final r = repo();
    final ok = await r.preloadWeeks([1, 2, 3], keepGoing: () async => ++n <= 1);
    expect(ok, isFalse);
    expect(server.calls, [reset, change(7), reset]);
  });

  test('přednačítání respektuje delší platnost vzdálených týdnů', () async {
    final key = TimetableRepository.cacheKey(DateTime(2026, 12, 21));
    await repo().fetchWeek(1);
    // zestárnout záznam o hodinu
    final f = dir.listSync().whereType<File>().firstWhere(
      (f) => f.readAsStringSync().contains('"monday":"2026-12-21"'),
    );
    final at = (await cache.read(key))!.fetchedAt;
    final old = DateTime.now().subtract(const Duration(hours: 1));
    f.writeAsStringSync(
      f.readAsStringSync().replaceFirst(
        at.toIso8601String(),
        old.toIso8601String(),
      ),
    );
    server.calls.clear();
    await repo().preloadWeeks([1], maxAge: const Duration(hours: 12));
    expect(server.calls.where((c) => c.contains('value=')), isEmpty);
    await repo().preloadWeeks([1]);
    expect(server.calls.where((c) => c.contains('value=')), isNotEmpty);
  });
}
