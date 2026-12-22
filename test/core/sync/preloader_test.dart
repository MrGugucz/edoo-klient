import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:edoo_klient/core/sync/preloader.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<String> log;
  setUp(() => log = []);

  PreloadStep step(String name, {bool goOn = true}) => (_) async {
    log.add(name);
    return goOn;
  };

  test('kroky běží v daném pořadí', () async {
    await Preloader(
      steps: [step('a'), step('b'), step('c')],
      allowed: () async => true,
    ).run();
    expect(log, ['a', 'b', 'c']);
  });

  test('když není povoleno, neběží žádný krok', () async {
    await Preloader(steps: [step('a')], allowed: () async => false).run();
    expect(log, isEmpty);
  });

  test('povolení se hlídá i mezi kroky (wifi → mobilní data)', () async {
    var wifi = true;
    await Preloader(
      steps: [
        (_) async {
          log.add('a');
          wifi = false;
          return true;
        },
        step('b'),
      ],
      allowed: () async => wifi,
    ).run();
    expect(log, ['a']);
  });

  test('krok hlásí offline (false) → další kroky neběží', () async {
    await Preloader(
      steps: [step('a', goOn: false), step('b')],
      allowed: () async => true,
    ).run();
    expect(log, ['a']);
  });

  test('chyba jednoho kroku nezastaví další', () async {
    await Preloader(
      steps: [(_) async => throw StateError('x'), step('b')],
      allowed: () async => true,
    ).run();
    expect(log, ['b']);
  });

  test('cancel uprostřed: další neběží a krok to pozná', () async {
    final gate = Completer<void>();
    bool? goOnAfterCancel;
    final p = Preloader(
      steps: [
        (keepGoing) async {
          log.add('a');
          await gate.future;
          goOnAfterCancel = await keepGoing();
          return true;
        },
        step('b'),
      ],
      allowed: () async => true,
    );
    final running = p.run();
    await pumpEventQueue();
    p.cancel();
    gate.complete();
    await running;
    expect(log, ['a']);
    expect(goOnAfterCancel, isFalse);
  });

  test('druhé run za běhu nic nezdvojí, po cancel začne znovu', () async {
    final gate = Completer<void>();
    final p = Preloader(
      steps: [
        (_) async {
          log.add('a');
          await gate.future;
          return true;
        },
      ],
      allowed: () async => true,
    );
    final first = p.run();
    final second = p.run();
    await pumpEventQueue();
    expect(log, ['a']);
    p.cancel();
    final third = p.run();
    await pumpEventQueue();
    expect(log, ['a', 'a']);
    gate.complete();
    await Future.wait([first, second, third]);
  });

  test('mobilní data se řídí nastavením, wifi a kabel jsou vždy', () {
    const mobile = [ConnectivityResult.mobile, ConnectivityResult.vpn];
    expect(preloadAllowed(mobile, onCellular: false), isFalse);
    expect(preloadAllowed(mobile, onCellular: true), isTrue);
    expect(
      preloadAllowed([
        ConnectivityResult.wifi,
        ConnectivityResult.mobile,
      ], onCellular: false),
      isTrue,
    );
    expect(
      preloadAllowed([ConnectivityResult.ethernet], onCellular: false),
      isTrue,
    );
  });
}
