import 'dart:io';

import 'package:dio/dio.dart';
import 'package:edoo_klient/core/session/cookie_vault.dart';
import 'package:edoo_klient/core/session/edoo_client.dart';
import 'package:edoo_klient/core/session/network_error.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_adapter.dart';
import '../../support/fixtures.dart';
import '../../support/memory_vault.dart';

/// Zápisové akce: odeslat právě jednou a poctivě říct, jak to dopadlo.
void main() {
  late FakeAdapter adapter;
  late EdooClient client;
  const action = '/overview/updates?id=1&do=updates-archive';

  setUp(() {
    adapter = FakeAdapter();
    client = EdooClient(
      host: 'skola.edookit.net',
      vault: MemoryCookieVault(),
      dio: Dio()..httpClientAdapter = adapter,
      retryDelays: const [Duration.zero, Duration.zero],
    );
  });

  FakeReply redirect(String to) => FakeReply(
    302,
    '',
    headers: {
      'location': [to],
    },
  );

  test('akce proběhne a vrátí výslednou stránku', () async {
    adapter
      ..on('GET', action, (_) => redirect('/overview/updates'))
      ..on('GET', '/overview/updates', (_) => FakeReply(200, loggedInStub));
    expect(await client.act(action), loggedInStub);
  });

  test('spadlé spojení: jediný pokus a „nevíme, jestli proběhla“', () async {
    adapter.on('GET', action, (_) => throw const HttpException('closed'));
    await expectLater(
      client.act(action),
      throwsA(isA<UncertainResultException>()),
    );
    expect(adapter.log, hasLength(1));
  });

  test('server vůbec nedostupný: jistě neproběhla, jediný pokus', () async {
    adapter.on(
      'GET',
      action,
      (o) => throw DioException.connectionError(
        requestOptions: o,
        reason: 'bez sítě',
        error: const SocketException('Failed host lookup'),
      ),
    );
    await expectLater(client.act(action), throwsA(predicate(isOfflineError)));
    expect(adapter.log, hasLength(1));
  });

  test('akce proběhla, jen se nenačetla stránka po ní → úspěch', () async {
    adapter
      ..on('GET', action, (_) => redirect('/overview/updates'))
      ..on('GET', '/overview/updates', (_) => throw const SocketException('x'));
    expect(await client.act(action), isNull);
    expect(
      adapter.log.where((o) => o.uri.queryParameters.containsKey('do')),
      hasLength(1),
    );
  });

  test('vypršelé přihlášení při akci', () async {
    adapter.on('GET', action, (_) => redirect('/user/login'));
    await expectLater(
      client.act(action),
      throwsA(isA<SessionExpiredException>()),
    );
  });

  test('formulář: opakovaná pole a soubor, právě jednou', () async {
    final f = File('${Directory.systemTemp.createTempSync('mp').path}/a.txt')
      ..writeAsStringSync('ahoj');
    adapter
      ..on('POST', '/messages/new', (_) => redirect('/overview/sent'))
      ..on('GET', '/overview/sent', (_) => FakeReply(200, loggedInStub));
    await client.postMultipart(
      '/messages/new',
      {
        'recipients[]': ['5', '6'],
        'subject': ['Předmět'],
      },
      [(field: 'file1', name: 'Úkol.txt', file: f)],
    );
    final data = adapter.log.first.data as FormData;
    expect(data.fields.map((e) => '${e.key}=${e.value}'), [
      'recipients[]=5',
      'recipients[]=6',
      'subject=Předmět',
    ]);
    expect(data.files.single.key, 'file1');
    expect(data.files.single.value.filename, 'Úkol.txt');
    expect(adapter.log.where((o) => o.method == 'POST'), hasLength(1));
  });

  test('formulář: chyba serveru = nejistý výsledek, bez opakování', () async {
    adapter.on('POST', '/messages/new', (_) => FakeReply(500, 'chyba'));
    await expectLater(
      client.postMultipart('/messages/new', {}, const []),
      throwsA(isA<UncertainResultException>()),
    );
    expect(adapter.log, hasLength(1));
  });

  test('čtení po chvilkové chybě 500 se zopakuje', () async {
    var n = 0;
    adapter.on(
      'GET',
      '/',
      (_) => ++n == 1 ? FakeReply(500, '') : FakeReply(200, loggedInStub),
    );
    expect(await client.getHtml('/'), loggedInStub);
  });

  test('trvalá chyba 500 není „offline“', () async {
    adapter.on('GET', '/', (_) => FakeReply(500, ''));
    Object? error;
    try {
      await client.getHtml('/');
    } catch (e) {
      error = e;
    }
    expect(error, isNotNull);
    expect(isOfflineError(error!), isFalse);
  });

  group('chyba 500 s přihlášením', () {
    late MemoryCookieVault vault;
    setUp(() async {
      vault = MemoryCookieVault();
      await vault.save([
        StoredCookie(name: 's', value: 'stara', domain: 'skola.edookit.net'),
      ]);
      client = EdooClient(
        host: 'skola.edookit.net',
        vault: vault,
        dio: Dio()..httpClientAdapter = adapter,
        retryDelays: const [Duration.zero, Duration.zero],
      );
    });
    FakeReply fail(RequestOptions _) => FakeReply(500, 'Server Error');

    test('nejde nic, ale bez cookies ano → vypršelé přihlášení', () async {
      adapter
        ..on('GET', '/evaluation/', fail)
        ..on('GET', '/', fail)
        ..on(
          'GET',
          '/user/login',
          (_) => FakeReply(
            200,
            'login',
            headers: {
              'set-cookie': ['s=anonymni; path=/'],
            },
          ),
        );
      await expectLater(
        client.getHtml('/evaluation/'),
        throwsA(isA<SessionExpiredException>()),
      );
      final probe = adapter.log.singleWhere((o) => o.uri.path == '/user/login');
      expect(probe.headers.containsKey('cookie'), isFalse);
      expect((await vault.load()).single.value, 'stara');
    });

    test('rozbitá jen jedna stránka → chyba, ne přihlášení', () async {
      adapter
        ..on('GET', '/evaluation/', fail)
        ..on('GET', '/', (_) => FakeReply(200, loggedInStub));
      await expectLater(
        client.getHtml('/evaluation/'),
        throwsA(isA<DioException>()),
      );
    });

    test('výpadek celého serveru → chyba, ne přihlášení', () async {
      adapter
        ..on('GET', '/', fail)
        ..on('GET', '/user/login', fail);
      await expectLater(client.getHtml('/'), throwsA(isA<DioException>()));
    });
  });
}
