import 'dart:io';

import 'package:edoo_klient/core/providers.dart';
import 'package:edoo_klient/core/session/edoo_client.dart';
import 'package:edoo_klient/core/settings.dart';
import 'package:edoo_klient/features/grades/grades_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/memory_vault.dart';

void main() {
  late Directory dir;
  late ProviderContainer c;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    dir = Directory.systemTemp.createTempSync('auth');
    c = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(
          await SharedPreferences.getInstance(),
        ),
        cacheDirProvider.overrideWithValue(dir),
        cookieVaultProvider.overrideWithValue(MemoryCookieVault()),
      ],
    );
    c.read(authProvider);
    await pumpEventQueue();
  });
  tearDown(() {
    c.dispose();
    dir.deleteSync(recursive: true);
  });

  test('ruční přihlášení po vypršení session znovu rozjede frontu', () async {
    final q = c.read(fetchQueueProvider);
    var valid = false;
    final waiting = q.run(() async {
      if (!valid) throw SessionExpiredException();
      return 1;
    });
    await pumpEventQueue();
    expect(q.paused, isTrue);
    expect(c.read(sessionExpiredProvider), isTrue);

    valid = true;
    c.read(authProvider.notifier).set(AuthState.loggedOut);
    c.read(authProvider.notifier).set(AuthState.loggedIn);

    expect(q.paused, isFalse);
    expect(c.read(sessionExpiredProvider), isFalse);
    expect(await waiting, 1);
  });

  test('smazání dat je zahodí i z paměti, nejen z disku', () async {
    final before = c.read(gradesResourceProvider);
    await before.put(const GradesData([], []));
    expect(before.state.data, isNotNull);

    await c.read(localDataProvider).clear();

    final after = c.read(gradesResourceProvider);
    expect(after.state.data, isNull);
    expect(await c.read(cacheStoreProvider).read('grades:v1'), isNull);
  });
}
