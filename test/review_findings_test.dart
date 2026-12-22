import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:edoo_klient/core/providers.dart';
import 'package:edoo_klient/core/session/cookie_vault.dart';
import 'package:edoo_klient/core/session/edoo_client.dart';
import 'package:edoo_klient/core/session/session_recovery.dart';
import 'package:edoo_klient/core/settings.dart';
import 'package:edoo_klient/core/sync/cache_store.dart';
import 'package:edoo_klient/core/sync/cached_resource.dart';
import 'package:edoo_klient/core/sync/fetch_queue.dart';
import 'package:edoo_klient/core/theme.dart';
import 'package:edoo_klient/features/grades/add_grade_sheet.dart';
import 'package:edoo_klient/features/grades/grade_models.dart';
import 'package:edoo_klient/features/grades/grades_parser.dart';
import 'package:edoo_klient/features/grades/grades_repository.dart';
import 'package:edoo_klient/features/login/login_screen.dart';
import 'package:edoo_klient/features/login/logout.dart';
import 'package:edoo_klient/features/shell/page_url.dart';
import 'package:edoo_klient/features/timetable/timetable_models.dart';
import 'package:edoo_klient/features/timetable/timetable_providers.dart';
import 'package:edoo_klient/features/timetable/timetable_repository.dart';
import 'package:edoo_klient/features/timetable/timetable_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_adapter.dart';
import 'support/fixtures.dart';
import 'support/memory_vault.dart';

/// Chyby nalezené závěrečnou kontrolou kódu před v0.1.0.
void main() {
  late SharedPreferences prefs;
  late Directory dir;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    dir = Directory.systemTemp.createTempSync('review');
  });
  tearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  TimetableWeek week(
    DateTime monday, {
    List<Lesson> lessons = const [],
    List<TimetableEvent> events = const [],
  }) => TimetableWeek(
    monday: monday,
    periods: const [Period(number: 1, start: '07:30', end: '08:15')],
    days: [
      for (var i = 0; i < 5; i++)
        DateTime(monday.year, monday.month, monday.day + i),
    ],
    lessons: lessons,
    events: events,
  );

  group('rozvrh', () {
    Future<(List<DateTime>, WidgetRef)> pump(
      WidgetTester t, {
      required DateTime Function() now,
      required TimetableWeek Function(DateTime monday) data,
    }) async {
      t.view.physicalSize = const Size(375, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final asked = <DateTime>[];
      late WidgetRef ref;
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            cacheDirProvider.overrideWithValue(dir),
            clockProvider.overrideWithValue(now),
            timetableRepositoryProvider.overrideWithValue(
              TimetableRepository(
                EdooClient(
                  host: 'skola.edookit.net',
                  vault: MemoryCookieVault(),
                ),
                FetchQueue()..pause(),
                CacheStore(dir),
                now: now,
                idleReset: null,
              ),
            ),
            timetableWeekProvider.overrideWith((ref, monday) {
              asked.add(monday);
              return Stream.value(
                ResourceState(data: data(monday), fetchedAt: now()),
              );
            }),
          ],
          child: MaterialApp(
            theme: buildTheme(Brightness.dark),
            home: Consumer(
              builder: (_, r, _) {
                ref = r;
                return const TimetableScreen();
              },
            ),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 500));
      return (asked, ref);
    }

    testWidgets('po víkendu na pozadí ukáže nový týden a dnešní den', (
      t,
    ) async {
      var now = DateTime(2026, 12, 18, 20); // pátek
      final (asked, ref) = await pump(
        t,
        now: () => now,
        data: (m) => week(
          m,
          lessons: [
            for (var i = 0; i < 5; i++)
              Lesson(
                id: '$i',
                day: DateTime(m.year, m.month, m.day + i),
                period: 1,
                subject: 'D${m.day + i}',
              ),
          ],
        ),
      );
      expect(asked, contains(DateTime(2026, 12, 14)));
      expect(find.text('D18'), findsOneWidget);

      now = DateTime(2026, 12, 21, 7); // pondělí
      ref.read(todayProvider.notifier).refresh();
      await t.pumpAndSettle();
      expect(asked, contains(DateTime(2026, 12, 21)));
      expect(find.text('Tento týden'), findsOneWidget);
      expect(find.text('D21'), findsOneWidget);
      expect(find.text('D18'), findsNothing);
    });

    testWidgets('ručně vybraný den se s novým dnem nepřepne', (t) async {
      var now = DateTime(2026, 12, 15, 20); // úterý
      final (_, ref) = await pump(
        t,
        now: () => now,
        data: (m) => week(
          m,
          lessons: [
            for (var i = 0; i < 5; i++)
              Lesson(
                id: '$i',
                day: DateTime(m.year, m.month, m.day + i),
                period: 1,
                subject: 'D${m.day + i}',
              ),
          ],
        ),
      );
      await t.tap(find.text('Pá'));
      await t.pumpAndSettle();
      now = DateTime(2026, 12, 16, 7);
      ref.read(todayProvider.notifier).refresh();
      await t.pumpAndSettle();
      expect(find.text('D18'), findsOneWidget);
    });

    testWidgets('rychlé klepání na šipky týdnů nespadne', (t) async {
      await pump(t, now: () => DateTime(2026, 12, 16), data: week);
      for (final tip in ['Další týden', 'Předchozí týden', 'Další týden']) {
        await t.tap(find.byTooltip(tip));
        await t.pump(const Duration(milliseconds: 60));
      }
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });

    testWidgets('týden bez hodin, ale s akcí: akce je vidět', (t) async {
      await pump(
        t,
        now: () => DateTime(2026, 12, 22),
        data: (m) => week(
          m,
          events: [
            TimetableEvent(
              day: DateTime(2026, 12, 22),
              title: 'Vánoční akademie',
              allDay: true,
            ),
          ],
        ),
      );
      expect(find.text('Vánoční akademie'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  group('odhlášení a soukromí', () {
    test('fronta po clear: čekající i odmítnuté úlohy zmizí', () async {
      var expired = 0;
      final q = FetchQueue(onSessionExpired: () => expired++);
      final gate = Completer<void>();
      final running = q.run(() async {
        await gate.future;
        throw SessionExpiredException();
      }, stateful: true);
      final waiting = q.run(() async => 1, stateful: true);
      final results = Future.wait([
        expectLater(running, throwsA(anything)),
        expectLater(waiting, throwsA(isA<QueueClearedException>())),
      ]);
      q.clear();
      gate.complete();
      await results;
      expect(expired, 0);
      expect(q.paused, isFalse);
    });

    test('zavřená cache už nic nezapíše', () async {
      final c = CacheStore(dir);
      await c.write('a', 1);
      await c.close();
      await c.write('b', 2);
      expect(dir.existsSync() ? dir.listSync() : const [], isEmpty);
    });

    test('odhlášení smaže i vlastní známky a nevyvolá přihlášení', () async {
      final vault = MemoryCookieVault();
      await vault.save([
        StoredCookie(name: 'a', value: '1', domain: 'skola.edookit.net'),
      ]);
      final dio = Dio()
        ..httpClientAdapter = (FakeAdapter()
          ..on('GET', '/user/logout', (_) => FakeReply(200, '')));
      final c = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          cacheDirProvider.overrideWithValue(dir),
          cookieVaultProvider.overrideWithValue(vault),
          edooClientProvider.overrideWithValue(
            EdooClient(host: 'skola.edookit.net', vault: vault, dio: dio),
          ),
          webDataCleanerProvider.overrideWithValue(() async {}),
        ],
      );
      addTearDown(c.dispose);
      final states = <AuthState>[];
      c.listen(authProvider, (_, n) => states.add(n));
      await pumpEventQueue();
      await c
          .read(customGradesProvider.notifier)
          .add(
            const CustomGrade(
              id: 'x',
              courseId: '1',
              periodLabel: 'P',
              value: 1,
              weight: 1,
            ),
          );
      final gate = Completer<void>();
      unawaited(
        c
            .read(fetchQueueProvider)
            .run(() async {
              await gate.future;
              throw SessionExpiredException();
            })
            .then<void>((_) {}, onError: (_) {}),
      );
      final out = c.read(logoutProvider)();
      gate.complete();
      await out;
      await pumpEventQueue();
      expect(states.last, AuthState.loggedOut);
      expect(c.read(sessionExpiredProvider), isFalse);
      expect(await vault.load(), isEmpty);
      expect(await c.read(customGradesProvider.future), isEmpty);
    });

    test('zrušená obnova přihlášení už nic neudělá', () async {
      final gate = Completer<SilentLogin>();
      final log = <String>[];
      var silentRuns = 0;
      final r = SessionRecovery(
        silent: () {
          silentRuns++;
          return silentRuns == 1 ? gate.future : Future.value(SilentLogin.ok);
        },
        interactive: () async {
          log.add('interactive');
          return false;
        },
        onRecovered: () => log.add('recovered'),
        onGivenUp: () => log.add('givenUp'),
      );
      final first = r.recover();
      r.cancel();
      gate.complete(SilentLogin.needsUser);
      await first;
      expect(log, isEmpty);
      await r.recover();
      expect(log, ['recovered']);
    });
  });

  test('stránka se sama načte znovu, jen když to nic neprovede', () {
    const h = 'skola.edookit.net';
    bool ok(String u, [String? m]) =>
        isRepeatable(Uri.parse(u), method: m, host: h);
    expect(ok('https://$h/materials/?page=2', 'GET'), isTrue);
    expect(ok('https://$h/materials/'), isTrue);
    expect(ok('https://$h/messages/new', 'POST'), isFalse);
    expect(ok('https://$h/overview/?id=5&do=markRead'), isFalse);
    expect(ok('https://$h/overview/?box-do=x&do=box-archive'), isFalse);
    expect(ok('https://$h/user/logout'), isFalse);
    expect(ok('mailto:a@example.com'), isFalse);
    expect(ok('https://jinam.cz/'), isFalse);
  });

  test('název stahovaného souboru nemůže utéct ze složky', () {
    expect(safeFileName('Úkol č. 1.pdf'), 'Úkol č. 1.pdf');
    expect(
      safeFileName(r'..\..\a/b:c.pdf'),
      isNot(contains(RegExp(r'[\\/:]'))),
    );
    expect(safeFileName('..'), 'soubor');
    expect(safeFileName(null), 'soubor');
    expect(safeFileName('${'a' * 300}.pdf').length, lessThanOrEqualTo(120));
    expect(safeFileName('${'a' * 300}.pdf'), endsWith('.pdf'));
  });

  group('klient', () {
    late FakeAdapter adapter;
    late EdooClient client;
    setUp(() async {
      adapter = FakeAdapter();
      final vault = MemoryCookieVault();
      await vault.save([
        StoredCookie(name: 's', value: '1', domain: 'skola.edookit.net'),
      ]);
      client = EdooClient(
        host: 'skola.edookit.net',
        vault: vault,
        dio: Dio()..httpClientAdapter = adapter,
        retryDelays: const [],
      );
    });

    test('přesměrování na http zůstane na https a stejném serveru', () async {
      adapter
        ..on(
          'GET',
          '/a',
          (_) => FakeReply(
            302,
            '',
            headers: {
              'location': ['http://skola.edookit.net/b/x'],
            },
          ),
        )
        ..on('GET', '/b/x', (_) => FakeReply(200, loggedInStub));
      expect(await client.getHtml('/a'), loggedInStub);
      expect(adapter.log.last.uri.toString(), 'https://skola.edookit.net/b/x');
    });

    test('příloha: cookies jen škole, ne cizímu úložišti', () async {
      adapter
        ..on(
          'GET',
          '/file',
          (_) => FakeReply(
            302,
            '',
            headers: {
              'location': ['https://cdn.example.com/data'],
            },
          ),
        )
        ..on('GET', '/data', (_) => FakeReply(200, 'PDF'));
      final f = File('${dir.path}/x.pdf');
      await client.download(Uri.parse('https://skola.edookit.net/file'), f);
      expect(f.readAsStringSync(), 'PDF');
      expect(adapter.log.first.headers['cookie'], 's=1');
      expect(adapter.log.last.headers.containsKey('cookie'), isFalse);
    });

    test('příloha po vypršení → SessionExpired, ne uložená stránka', () async {
      adapter.on(
        'GET',
        '/file',
        (_) => FakeReply(
          302,
          '',
          headers: {
            'location': ['/user/login'],
          },
        ),
      );
      final f = File('${dir.path}/x.pdf');
      await expectLater(
        client.download(Uri.parse('https://skola.edookit.net/file'), f),
        throwsA(isA<SessionExpiredException>()),
      );
      expect(f.existsSync(), isFalse);
    });
  });

  test('stará cache v jiném formátu = jako by nebyla', () async {
    final cache = CacheStore(dir);
    await cache.write('k', {'jiny': 'format'});
    final r = CachedResource<int>(
      key: 'k',
      cache: cache,
      queue: FetchQueue(),
      fetch: () async => 7,
      toJson: (v) => v,
      fromJson: (j) => j! as int,
    );
    final states = await r.watch().take(2).toList();
    expect(states.last.data, 7);
  });

  test('druhé pololetí: každé období má svou kartu a svůj průměr', () {
    String period(String label, String avg, String mark) =>
        '''
<tr><th>$label</th><td class="evalArcContainer" rowspan="2">
<div class="eval_arc" title=""><div class="arc">$avg</div></div></td></tr>
<tr><td class="evaluationsRow"><span class="summary-list">
<span title="T, Váha: 1">$mark</span></span></td></tr>''';
    final s = parseSubjects('''
<div class="cssHack-box"><ul class="table_row"><li class="c1"><p>
<a class="main-highlight" href="/courses/detail?courseId=5">M - Matematika</a>
<span class="link_info">M - 2.XYZ</span></p></li>
<li class="c2"><table class="coursesEvaluation">
${period('1. pololetí 26/27', '1,00', '1')}
${period('2. pololetí 26/27', '3,00', '3')}
</table></li></ul></div>''');
    expect(s.map((x) => x.periodLabel), [
      '1. pololetí 26/27',
      '2. pololetí 26/27',
    ]);
    expect(s.map((x) => x.shownAverage), [1.0, 3.0]);
    expect(s.map((x) => x.grades.single.raw), ['1', '3']);
    expect(s.map((x) => x.grades.single.id).toSet(), hasLength(2));
  });

  group('klávesnice na telefonu', () {
    Future<void> phone(WidgetTester t, Widget home) async {
      t.view.physicalSize = const Size(375, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            theme: buildTheme(Brightness.dark),
            builder: (c, child) => MediaQuery(
              data: MediaQuery.of(c)
                  .copyWith(textScaler: const TextScaler.linear(1.6)),
              child: child!,
            ),
            home: home,
          ),
        ),
      );
    }

    testWidgets('přidání známky s vlastní váhou jde dokončit', (t) async {
      (double, double)? result;
      await phone(
        t,
        Builder(
          builder: (c) => Scaffold(
            body: TextButton(
              onPressed: () async =>
                  result = await showAddGradeSheet(c, const [1, 0.6]),
              child: const Text('otevřít'),
            ),
          ),
        ),
      );
      await t.tap(find.text('otevřít'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Vlastní'));
      await t.tap(find.text('Vlastní'));
      await t.pumpAndSettle();
      t.view.viewInsets = const FakeViewPadding(bottom: 300);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.enterText(find.byType(TextField), '0,5');
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Přidat'));
      await t.pumpAndSettle();
      await t.tap(find.text('Přidat'));
      await t.pumpAndSettle();
      expect(result, (1.0, 0.5));
    });

    testWidgets('přihlášení s klávesnicí nepřeteče', (t) async {
      await phone(t, const LoginScreen());
      t.view.viewInsets = const FakeViewPadding(bottom: 300);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  });

  test('adresa školy: velká písmena a https nevadí', () {
    expect(
      normalizeHost(' HTTPS://Skola.Edookit.net/timetable '),
      'skola.edookit.net',
    );
  });
}
