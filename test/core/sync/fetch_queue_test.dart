import 'package:edoo_klient/core/session/edoo_client.dart';
import 'package:edoo_klient/core/sync/fetch_queue.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> tick([int ms = 10]) =>
      Future.delayed(Duration(milliseconds: ms));

  test('stavové úlohy nikdy neběží souběžně', () async {
    final q = FetchQueue();
    var running = 0, maxRunning = 0;
    await Future.wait(
      List.generate(
        5,
        (_) => q.run(() async {
          running++;
          if (running > maxRunning) maxRunning = running;
          await tick();
          running--;
        }, stateful: true),
      ),
    );
    expect(maxRunning, 1);
  });

  test('nestavové úlohy běží nejvýš po třech', () async {
    final q = FetchQueue(poolSize: 3);
    var running = 0, maxRunning = 0;
    await Future.wait(
      List.generate(
        10,
        (_) => q.run(() async {
          running++;
          if (running > maxRunning) maxRunning = running;
          await tick();
          running--;
        }),
      ),
    );
    expect(maxRunning, 3);
  });

  test('úloha uživatele předbíhá čekající úlohy na pozadí', () async {
    final q = FetchQueue();
    final order = <String>[];
    Future<void> job(String n) => q.run(() async {
      order.add(n);
      await tick();
    }, stateful: true);
    final all = [job('b1'), job('b2'), job('b3')];
    all.add(
      q.run(
        () async => order.add('user'),
        stateful: true,
        priority: Priority.user,
      ),
    );
    await Future.wait(all);
    expect(order, ['b1', 'user', 'b2', 'b3']);
  });

  test('vypršení session frontu pozastaví a po resume doběhne', () async {
    var expired = 0;
    final q = FetchQueue(onSessionExpired: () => expired++);
    await expectLater(
      q.run(() async => throw SessionExpiredException()),
      throwsA(isA<SessionExpiredException>()),
    );
    expect(q.paused, isTrue);
    expect(expired, 1);
    var ran = false;
    final pending = q.run(() async => ran = true);
    await tick();
    expect(ran, isFalse);
    q.resume();
    await pending;
    expect(ran, isTrue);
  });
}
