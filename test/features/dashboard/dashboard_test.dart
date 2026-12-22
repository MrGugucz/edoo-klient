import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:edoo_klient/core/providers.dart';
import 'package:edoo_klient/core/session/edoo_client.dart';
import 'package:edoo_klient/core/settings.dart';
import 'package:edoo_klient/core/sync/cached_resource.dart';
import 'package:edoo_klient/core/theme.dart';
import 'package:edoo_klient/features/dashboard/dashboard_models.dart';
import 'package:edoo_klient/features/dashboard/dashboard_parser.dart';
import 'package:edoo_klient/features/dashboard/dashboard_providers.dart';
import 'package:edoo_klient/features/dashboard/dashboard_screen.dart';
import 'package:edoo_klient/features/dashboard/upcoming_day.dart';
import 'package:edoo_klient/features/inbox/inbox_models.dart';
import 'package:edoo_klient/features/shell/menu_provider.dart';
import 'package:edoo_klient/features/timetable/timetable_models.dart';
import 'package:edoo_klient/features/timetable/timetable_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_adapter.dart';
import '../../support/fixtures.dart';
import '../../support/memory_vault.dart';

const _empty = '<html><body><a href="/user/logout">Odhlásit</a></body></html>';

Lesson lesson(DateTime day, int period, String subject) =>
    Lesson(id: '$day$period', day: day, period: period, subject: subject);

TimetableWeek week(DateTime monday, List<Lesson> lessons) => TimetableWeek(
  monday: monday,
  periods: const [
    Period(number: 1, start: '07:30', end: '08:15'),
    Period(number: 2, start: '08:25', end: '09:10'),
  ],
  days: [
    for (var i = 0; i < 5; i++)
      DateTime(monday.year, monday.month, monday.day + i),
  ],
  lessons: lessons,
);

void main() {
  group('parser', () {
    test('všechny boxy', () {
      final d = parseDashboard(fixture('synthetic/dashboard.html'));
      expect(d.unreadCount, 2);
      expect(d.unread.map((n) => n.title), ['Kmitání', 'Výlet do hor']);
      expect(d.unread.first.href, '/exams/detail?assignment=202');
      expect(d.unread.first.kind, InboxKind.exam);
      expect(d.unread.first.subtitle, 'Ing. Bohuslav Smyšlený');
      expect(
        d.unread.first.markReadHref,
        contains('do=dashboard-whatsNew-markAsRead'),
      );
      expect(d.requiresAction.single.title, 'Souhlas s focením');
      expect(d.grades.map((g) => g.raw), ['1-', '3', '2+']);
      expect(d.grades[0].weight, 0.4);
      expect(d.grades[1].summary, isTrue);
      expect(d.grades[2].href, '/evaluation/detail?evaluationId=404');
      expect(d.trends, [1.0, 0.8, 0.45]);
      expect(d.attendance!.week.map((w) => w.state), [
        DayPresence.absent,
        DayPresence.notRecorded,
        DayPresence.unknown,
      ]);
      expect(d.attendance!.totals.last.count, 12);
      final a = d.achievements.single;
      expect(a.name, 'Zlatý žák');
      expect(a.date, '19. 6. 2026');
      expect(a.xp, '50 XP');
      expect(a.description, 'Skvělá práce v předmětu.');
    });

    test('škola boxy nemá → prázdné, bez výjimky', () {
      final d = parseDashboard(_empty);
      expect(d.unread, isEmpty);
      expect(d.unreadCount, 0);
      expect(d.grades, isEmpty);
      expect(d.attendance, isNull);
      expect(d.actionUnknown, isFalse);
    });

    test('neznámý obsah K vyřízení se nezamlčí', () {
      final d = parseDashboard(
        '$_empty<div id="requires-action-container"><div class="box-heading">'
        'K vyřízení</div><p>Něco nového</p></div>',
      );
      expect(d.requiresAction, isEmpty);
      expect(d.actionUnknown, isTrue);
    });

    test('odhlášená stránka → FormatException; JSON tam a zpět', () {
      expect(() => parseDashboard('<p>x</p>'), throwsFormatException);
      final d = parseDashboard(fixture('synthetic/dashboard.html'));
      final back = Dashboard.fromJson(
        (jsonDecode(jsonEncode(d.toJson())) as Map).cast(),
      );
      expect(jsonEncode(back.toJson()), jsonEncode(d.toJson()));
    });
  });

  group('který den ukázat', () {
    final mon = DateTime(2026, 12, 14), nextMon = DateTime(2026, 12, 21);
    final thisWeek = week(mon, [
      lesson(DateTime(2026, 12, 17), 1, 'A'),
      lesson(DateTime(2026, 12, 17), 2, 'B'),
      lesson(DateTime(2026, 12, 18), 1, 'C'),
    ]);
    final next = week(nextMon, [lesson(DateTime(2026, 12, 22), 1, 'D')]);

    DateTime? day(DateTime now) => upcomingDay([thisWeek, next], now)?.day;

    test('dnes, dokud neskončí poslední hodina', () {
      expect(day(DateTime(2026, 12, 17, 7)), DateTime(2026, 12, 17));
      expect(day(DateTime(2026, 12, 17, 9, 9)), DateTime(2026, 12, 17));
      expect(day(DateTime(2026, 12, 17, 9, 11)), DateTime(2026, 12, 18));
    });

    test('víkend a prázdné dny se přeskočí', () {
      expect(day(DateTime(2026, 12, 19, 12)), DateTime(2026, 12, 22));
      expect(day(DateTime(2026, 12, 23)), isNull);
    });
  });

  group('stažení', () {
    late Directory dir;
    late FakeAdapter adapter;
    late ProviderContainer c;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      dir = Directory.systemTemp.createTempSync('dash');
      adapter = FakeAdapter()
        ..on(
          'GET',
          '/',
          (_) => FakeReply(200, fixture('synthetic/dashboard.html')),
        );
      c = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(
            await SharedPreferences.getInstance(),
          ),
          cacheDirProvider.overrideWithValue(dir),
          edooClientProvider.overrideWithValue(
            EdooClient(
              host: 'skola.edookit.net',
              vault: MemoryCookieVault(),
              dio: Dio()..httpClientAdapter = adapter,
              retryDelays: const [],
            ),
          ),
        ],
      );
    });
    tearDown(() async {
      await c.read(cacheStoreProvider).flush();
      c.dispose();
      dir.deleteSync(recursive: true);
    });

    test('hlavní stránka se stáhne jednou pro Přehled i menu', () async {
      await Future.wait([
        c.read(dashboardResourceProvider).refresh(),
        c.read(menuResourceProvider).refresh(),
      ]);
      await c.read(menuResourceProvider).refresh();
      expect(adapter.log, hasLength(1));
      expect(c.read(menuResourceProvider).state.data, hasLength(3));
      expect(c.read(dashboardResourceProvider).state.data!.unreadCount, 2);
    });

    test('přečtení: hned zmizí; při chybě se vrátí', () async {
      final res = c.read(dashboardResourceProvider);
      await res.refresh();
      final item = res.state.data!.unread.first;
      await expectLater(
        c.read(dashboardActionsProvider).markRead(item),
        throwsA(anything),
      );
      expect(res.state.data!.unread, hasLength(2));

      adapter.on(
        'GET',
        item.markReadHref!,
        (_) => FakeReply(200, loggedInStub),
      );
      await c.read(dashboardActionsProvider).markRead(item);
      expect(res.state.data!.unread.single.title, 'Výlet do hor');
      expect(res.state.data!.unreadCount, 1);
    });
  });

  group('obrazovka', () {
    Future<void> pump(WidgetTester t, Size size, Dashboard d) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            cacheDirProvider.overrideWithValue(Directory.systemTemp),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 17, 7)),
            dashboardProvider.overrideWith(
              (ref) => Stream.value(
                ResourceState(data: d, fetchedAt: DateTime(2026, 12, 17, 7)),
              ),
            ),
            timetableWeekProvider.overrideWith(
              (ref, monday) => Stream.value(
                ResourceState(
                  data: week(monday, [
                    lesson(DateTime(2026, 12, 17), 1, 'DEJ'),
                  ]),
                  fetchedAt: DateTime(2026, 12, 17),
                ),
              ),
            ),
          ],
          child: MaterialApp(
            theme: buildTheme(Brightness.dark),
            home: const DashboardScreen(),
          ),
        ),
      );
      await t.pumpAndSettle();
    }

    for (final size in const [Size(375, 2400), Size(1280, 1600)]) {
      testWidgets('všechny karty na šířce ${size.width}', (t) async {
        await pump(
          t,
          size,
          parseDashboard(fixture('synthetic/dashboard.html')),
        );
        expect(t.takeException(), isNull);
        for (final s in [
          'Kmitání',
          'Souhlas s focením',
          '2+',
          'Rozvrh dnes',
          'Docházka',
          'Zlatý žák',
        ]) {
          expect(find.text(s), findsWidgets, reason: s);
        }
      });
    }

    testWidgets('prázdný Přehled: jen co dává smysl', (t) async {
      await pump(t, const Size(375, 1200), parseDashboard(_empty));
      expect(find.text('Vše je přečtené'), findsOne);
      expect(find.text('Vše je vyřízené'), findsOne);
      expect(find.text('Docházka'), findsNothing);
      expect(find.text('Poslední známky'), findsNothing);
      expect(t.takeException(), isNull);
    });
  });
}
