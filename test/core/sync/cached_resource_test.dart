import 'dart:io';

import 'package:edoo_klient/core/sync/cache_store.dart';
import 'package:edoo_klient/core/sync/cached_resource.dart';
import 'package:edoo_klient/core/sync/fetch_queue.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  late CacheStore cache;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('res_test');
    cache = CacheStore(dir);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  CachedResource<String> res(
    Future<String> Function() fetch, {
    Duration maxAge = const Duration(minutes: 5),
  }) => CachedResource<String>(
    key: 'k',
    cache: cache,
    queue: FetchQueue(),
    fetch: fetch,
    toJson: (s) => s,
    fromJson: (j) => j! as String,
    maxAge: maxAge,
  );

  test('nejdřív data z cache, pak čerstvá data', () async {
    await cache.write('k', 'A');
    final states = await res(
      () async => 'B',
      maxAge: Duration.zero,
    ).watch().take(2).toList();
    expect(states[0].data, 'A');
    expect(states[0].refreshing, isTrue);
    expect(states[1].data, 'B');
    expect(states[1].refreshing, isFalse);
    await pumpEventQueue(); // na disk se zapisuje až po zobrazení
    await cache.flush();
    expect((await cache.read('k'))!.json, 'B');
  });

  test('bez sítě zůstanou data z cache a příznak offline', () async {
    await cache.write('k', 'A');
    final states = await res(
      () async => throw const SocketException('x'),
      maxAge: Duration.zero,
    ).watch().take(2).toList();
    expect(states.last.data, 'A');
    expect(states.last.offline, isTrue);
    expect(states.last.refreshing, isFalse);
  });

  test('bez cache a bez sítě: žádná data, offline', () async {
    final states = await res(() async => throw const SocketException('x'))
        .watch()
        .take(2)
        .toList();
    expect(states.last.data, isNull);
    expect(states.last.offline, isTrue);
  });

  test('čerstvá cache se bez force znovu nestahuje', () async {
    await cache.write('k', 'A');
    var calls = 0;
    final r = res(() async {
      calls++;
      return 'B';
    });
    final first = await r.watch().first;
    expect(first.data, 'A');
    expect(first.refreshing, isFalse);
    await r.refresh();
    expect(calls, 0);
    await r.refresh(force: true);
    expect(calls, 1);
  });

  test(
    'po neúspěšné obnově se zkusí znovu, i když jsou data čerstvá',
    () async {
      await cache.write('k', 'A');
      var offline = true;
      final r = res(() async {
        if (offline) throw const SocketException('x');
        return 'B';
      });
      await r.refresh(force: true);
      expect(r.state.offline, isTrue);
      offline = false;
      await r.refresh();
      expect(r.state.data, 'B');
      expect(r.state.offline, isFalse);
    },
  );
}
