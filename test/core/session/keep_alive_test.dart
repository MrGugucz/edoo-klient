import 'package:edoo_klient/core/session/keep_alive.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('volá extendSession každých 5 minut, po stop už ne', () {
    fakeAsync((async) {
      var calls = 0;
      final k = SessionKeepAlive(() async => calls++);
      k.start();
      async.elapse(const Duration(minutes: 11));
      expect(calls, 2);
      k.stop();
      async.elapse(const Duration(minutes: 20));
      expect(calls, 2);
    });
  });

  test('opakovaný start nevytvoří druhý časovač', () {
    fakeAsync((async) {
      var calls = 0;
      final k = SessionKeepAlive(() async => calls++);
      k.start();
      k.start();
      async.elapse(const Duration(minutes: 5));
      expect(calls, 1);
      k.stop();
    });
  });
}
