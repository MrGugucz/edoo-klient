import 'dart:io';

import 'package:edoo_klient/core/sync/cache_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('cache_test'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('zápis a čtení vrátí stejná data a čas', () async {
    final store = CacheStore(dir);
    await store.write('timetable:2026-12-14', {
      'a': 1,
      'b': [1, 2],
    });
    final e = await store.read('timetable:2026-12-14');
    expect(e!.json, {
      'a': 1,
      'b': [1, 2],
    });
    expect(DateTime.now().difference(e.fetchedAt).inSeconds, lessThan(5));
  });

  test('neexistující klíč vrátí null', () async {
    expect(await CacheStore(dir).read('nic'), isNull);
  });

  test('clear smaže všechna data', () async {
    final store = CacheStore(dir);
    await store.write('x', 1);
    await store.clear();
    expect(await store.read('x'), isNull);
  });
}
