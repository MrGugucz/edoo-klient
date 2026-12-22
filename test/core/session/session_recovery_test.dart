import 'dart:async';

import 'package:edoo_klient/core/session/session_recovery.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<String> log;
  setUp(() => log = []);

  SessionRecovery make({
    required Future<SilentLogin> Function() silent,
    bool interactiveOk = true,
    Duration retry = const Duration(milliseconds: 20),
  }) => SessionRecovery(
    silent: () {
      log.add('silent');
      return silent();
    },
    interactive: () async {
      log.add('interactive');
      return interactiveOk;
    },
    onRecovered: () => log.add('recovered'),
    onGivenUp: () => log.add('givenUp'),
    retryDelay: retry,
  );

  test('tiché přihlášení stačí → uživatel nic nevidí', () async {
    await make(silent: () async => SilentLogin.ok).recover();
    expect(log, ['silent', 'recovered']);
  });

  test('Plus4U chce uživatele → ukáže se přihlášení', () async {
    await make(silent: () async => SilentLogin.needsUser).recover();
    expect(log, ['silent', 'interactive', 'recovered']);
  });

  test('uživatel přihlášení zavře → odhlášeno', () async {
    await make(
      silent: () async => SilentLogin.needsUser,
      interactiveOk: false,
    ).recover();
    expect(log, ['silent', 'interactive', 'givenUp']);
  });

  test('bez sítě se neodhlašuje, zkusí to později samo', () async {
    var n = 0;
    final r = make(
      silent: () async => ++n < 3 ? SilentLogin.unreachable : SilentLogin.ok,
    );
    await r.recover();
    expect(log, ['silent']);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(log, ['silent', 'silent', 'silent', 'recovered']);
  });

  test('pád tichého přihlášení → nabídne se ruční', () async {
    await make(silent: () async => throw StateError('x')).recover();
    expect(log, ['silent', 'interactive', 'recovered']);
  });

  test('souběžná volání spustí jen jedno přihlášení', () async {
    final gate = Completer<SilentLogin>();
    final r = make(silent: () => gate.future);
    final all = [r.recover(), r.recover(), r.recover()];
    gate.complete(SilentLogin.ok);
    await Future.wait(all);
    expect(log, ['silent', 'recovered']);
  });

  test('stop zruší čekající pokus (aplikace na pozadí)', () async {
    final r = make(silent: () async => SilentLogin.unreachable);
    await r.recover();
    r.stop();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(log, ['silent']);
  });
}
