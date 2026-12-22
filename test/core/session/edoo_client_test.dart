import 'dart:io';

import 'package:dio/dio.dart';
import 'package:edoo_klient/core/session/cookie_vault.dart';
import 'package:edoo_klient/core/session/edoo_client.dart';
import 'package:edoo_klient/core/sync/cached_resource.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_adapter.dart';
import '../../support/fixtures.dart';
import '../../support/memory_vault.dart';

void main() {
  late FakeAdapter adapter;
  late MemoryCookieVault vault;
  late EdooClient client;
  late Dio dio;

  setUp(() async {
    dio = Dio(BaseOptions(baseUrl: 'https://skola.edookit.net'));
    adapter = FakeAdapter();
    dio.httpClientAdapter = adapter;
    vault = MemoryCookieVault();
    await vault.save([
      StoredCookie(name: 'a', value: '1', domain: 'skola.edookit.net'),
      StoredCookie(name: 'b', value: '2', domain: 'skola.edookit.net'),
    ]);
    client = EdooClient(host: 'skola.edookit.net', vault: vault, dio: dio);
  });

  test('posílá cookies z vaultu a vrací tělo stránky', () async {
    adapter.on('GET', '/timetable/', (_) => FakeReply(200, loggedInStub));
    final html = await client.getHtml('/timetable/');
    expect(adapter.log.single.headers['cookie'], 'a=1; b=2');
    expect(html, loggedInStub);
  });

  test('Set-Cookie z odpovědi se uloží do vaultu', () async {
    adapter.on(
      'GET',
      '/timetable/',
      (_) => FakeReply(
        200,
        loggedInStub,
        headers: {
          'set-cookie': ['b=3; Path=/; HttpOnly'],
        },
      ),
    );
    await client.getHtml('/timetable/');
    final cookies = await vault.load();
    expect(cookies.firstWhere((c) => c.name == 'b').value, '3');
    expect(cookies.firstWhere((c) => c.name == 'a').value, '1');
  });

  test(
    'přihlašovací stránka místo obsahu vyhodí SessionExpiredException',
    () async {
      adapter.on(
        'GET',
        '/timetable/',
        (_) => FakeReply(200, fixture('login_page.html')),
      );
      expect(
        client.getHtml('/timetable/'),
        throwsA(isA<SessionExpiredException>()),
      );
    },
  );

  test('redirect na Plus4U vyhodí SessionExpiredException', () async {
    adapter.on(
      'GET',
      '/timetable/',
      (_) => FakeReply(
        302,
        '',
        headers: {
          'location': ['https://uuidentity.plus4u.net/oidc/auth'],
        },
      ),
    );
    expect(
      client.getHtml('/timetable/'),
      throwsA(isA<SessionExpiredException>()),
    );
  });

  test('následuje redirect a ukládá cookies z každého kroku', () async {
    adapter.on(
      'GET',
      '/timetable/?do=familyTimetable-resetFilter',
      (_) => FakeReply(
        302,
        '',
        headers: {
          'location': ['/timetable/'],
          'set-cookie': ['c=9; Path=/'],
        },
      ),
    );
    adapter.on('GET', '/timetable/', (_) => FakeReply(200, loggedInStub));
    final html = await client.getHtml(
      '/timetable/?do=familyTimetable-resetFilter',
    );
    expect(html, loggedInStub);
    expect(adapter.log.last.headers['cookie'], contains('c=9'));
  });

  test('extendSession posílá POST /oidc/extendSession', () async {
    adapter.on('POST', '/oidc/extendSession', (_) => FakeReply(200, '{}'));
    await client.extendSession();
    expect(adapter.log.single.method, 'POST');
  });

  test('mrtvé spojení po probuzení: GET se zopakuje', () async {
    var n = 0;
    adapter.on('GET', '/', (_) {
      if (++n < 3) throw const HttpException('Connection closed');
      return FakeReply(200, loggedInStub);
    });
    final c = EdooClient(
      host: 'skola.edookit.net',
      vault: vault,
      dio: dio,
      retryDelays: const [Duration.zero, Duration.zero],
    );
    expect(await c.getHtml('/'), loggedInStub);
    expect(n, 3);
  });

  test('trvalý výpadek se po pokusech ohlásí jako offline', () async {
    var n = 0;
    adapter.on('GET', '/', (_) {
      n++;
      throw const SocketException('x');
    });
    final c = EdooClient(
      host: 'skola.edookit.net',
      vault: vault,
      dio: dio,
      retryDelays: const [Duration.zero, Duration.zero],
    );
    await expectLater(c.getHtml('/'), throwsA(predicate(isOfflineError)));
    expect(n, 3);
  });

  test('odeslání formuláře se nikdy neopakuje', () async {
    var n = 0;
    adapter.on('POST', '/x', (_) {
      n++;
      throw const HttpException('Connection closed');
    });
    final c = EdooClient(
      host: 'skola.edookit.net',
      vault: vault,
      dio: dio,
      retryDelays: const [Duration.zero, Duration.zero],
    );
    await expectLater(c.postMultipart('/x', {}, const []), throwsA(anything));
    expect(n, 1);
  });

  test('opožděná odpověď staré session nepřepíše nové přihlášení', () async {
    adapter.on('GET', '/', (_) {
      vault.save([
        StoredCookie(name: 'a', value: 'nova', domain: 'skola.edookit.net'),
      ]);
      return FakeReply(
        200,
        loggedInStub,
        headers: {
          'set-cookie': ['a=anonymni; path=/'],
        },
      );
    });
    await client.getHtml('/');
    expect((await vault.load()).single.value, 'nova');
  });
}
