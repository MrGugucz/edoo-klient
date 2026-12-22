// Náhledy obrazovek s vymyšlenými daty (není součást běžných testů):
//   flutter test tool/screenshots_test.dart
// Obrázky vzniknou ve složce z proměnné EDOO_SHOTS (výchozí build/shots).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:edoo_klient/core/providers.dart';
import 'package:edoo_klient/core/settings.dart';
import 'package:edoo_klient/core/sync/cached_resource.dart';
import 'package:edoo_klient/core/theme.dart';
import 'package:edoo_klient/core/session/edoo_client.dart';
import 'package:edoo_klient/core/sync/fetch_queue.dart';
import 'package:edoo_klient/features/compose/compose_controller.dart';
import 'package:edoo_klient/features/compose/compose_form.dart';
import 'package:edoo_klient/features/compose/compose_screen.dart';
import 'package:edoo_klient/features/compose/draft_store.dart';
import 'package:edoo_klient/features/dashboard/dashboard_models.dart';
import 'package:edoo_klient/features/dashboard/dashboard_parser.dart';
import 'package:edoo_klient/features/dashboard/dashboard_providers.dart';
import 'package:edoo_klient/features/dashboard/dashboard_screen.dart';
import 'package:edoo_klient/features/detail/detail_parser.dart';
import 'package:edoo_klient/features/detail/detail_screen.dart';
import 'package:edoo_klient/features/detail/rich_text.dart';
import 'package:edoo_klient/features/inbox/inbox_parser.dart';
import 'package:edoo_klient/features/inbox/inbox_repository.dart';
import 'package:edoo_klient/features/inbox/inbox_screen.dart';
import 'package:edoo_klient/features/timetable/timetable_models.dart';
import 'package:edoo_klient/features/timetable/timetable_providers.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test/support/fixtures.dart';
import '../test/support/memory_vault.dart';

final _out = Directory(Platform.environment['EDOO_SHOTS'] ?? 'build/shots');

Future<void> _fonts() async {
  Future<void> load(String family, Iterable<File> files) async {
    final l = FontLoader(family);
    for (final f in files) {
      l.addFont(f.readAsBytes().then((b) => ByteData.sublistView(b)));
    }
    await l.load();
  }

  await load(
    'SourceSans3',
    Directory('assets/fonts')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.ttf') || f.path.endsWith('.otf')),
  );
  final flutter = File(Platform.resolvedExecutable).parent.path;
  for (final root in [
    '$flutter/../../../../bin/cache/artifacts/material_fonts',
    r'C:\Users\Public\none',
    '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts',
  ]) {
    final f = File('$root/MaterialIcons-Regular.otf');
    if (f.existsSync()) {
      await load('MaterialIcons', [f]);
      break;
    }
  }
}

void main() {
  late SharedPreferences prefs;
  setUpAll(() async {
    await _fonts();
    _out.createSync(recursive: true);
  });
  setUp(() async {
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  Future<void> shot(
    WidgetTester t,
    String name,
    Widget screen,
    List<Object> overrides, {
    Size size = const Size(390, 844),
  }) async {
    for (final b in Brightness.values) {
      t.view.physicalSize = size * 2;
      t.view.devicePixelRatio = 2;
      final key = GlobalKey();
      await t.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            cacheDirProvider.overrideWithValue(
              Directory.systemTemp.createTempSync('shot'),
            ),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 22, 9)),
            htmlImageProvider.overrideWith((ref, src) async => null),
            ...overrides.cast(),
          ],
          child: RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildTheme(b),
              home: screen,
            ),
          ),
        ),
      );
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 200));
      }
      await t.runAsync(() async {
        final o =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final img = await o.toImage(pixelRatio: 2);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        File('${_out.path}/$name-${b.name}.png')
            .writeAsBytesSync(png!.buffer.asUint8List());
      });
    }
    t.view.reset();
  }

  Stream<ResourceState<T>> data<T>(T v) =>
      Stream.value(ResourceState(data: v, fetchedAt: DateTime(2026, 12, 22)));

  testWidgets('schránka', (t) async {
    final items = parseInbox(fixture('synthetic/inbox.html'));
    await shot(t, 'schranka', const InboxScreen(), [
      inboxProvider.overrideWith((ref, _) => data(items)),
    ]);
  });

  testWidgets('psaní zprávy', (t) async {
    final c =
        ComposeController(
            path: '/messages/new',
            client: EdooClient(host: 'x.cz', vault: MemoryCookieVault()),
            queue: FetchQueue(),
            drafts: DraftStore(prefs),
            onExpired: () {},
          )
          ..form = parseCompose(fixture('synthetic/compose_new.html'))
          ..phase = ComposePhase.editing
          ..recipients = {'7'}
          ..subject = 'Výlet do hor'
          ..text =
              'Dobrý den,\n\nmám **dva dotazy** k výletu:\n'
              '1. V kolik je *sraz*?\n2. Co s sebou?\n\nDěkuji';
    await shot(
      t,
      'zprava',
      ComposeScreen(path: '/messages/new', controller: c),
      const [],
    );
  });

  testWidgets('přehled', (t) async {
    final base = parseDashboard(fixture('synthetic/dashboard.html'));
    final d = Dashboard(
      unread: base.unread,
      unreadCount: base.unreadCount,
      grades: [for (var i = 0; i < 6; i++) ...base.grades],
      trends: const [1, .8, 1, 1, 1, .8, 1, 1],
      attendance: const AttendanceSummary(
        week: [
          (label: 'Po', state: DayPresence.absent, note: ''),
          (label: 'Út', state: DayPresence.notRecorded, note: ''),
          (label: 'St', state: DayPresence.unknown, note: ''),
          (label: 'Čt', state: DayPresence.unknown, note: ''),
          (label: 'Pá', state: DayPresence.unknown, note: ''),
        ],
        totals: [
          (label: 'Absence', count: 1),
          (label: 'Absence omluvená', count: 12),
          (label: 'Školní akce', count: 3),
        ],
      ),
      achievements: [
        for (final (n, x) in const [
          ('Zlatý žák', 'course-golden'),
          ('Stříbrný žák', 'course-silver'),
          ('Bronzový žák', 'course-bronze'),
          ('Zlatý spolužák', 'average-golden'),
        ])
          Achievement(name: n, date: '19. 6. 2026', tier: x),
      ],
    );
    final overrides = [
      dashboardProvider.overrideWith((ref) => data(d)),
      timetableWeekProvider.overrideWith(
        (ref, monday) => data(
          TimetableWeek(
            monday: monday,
            periods: const [
              Period(number: 1, start: '07:30', end: '08:15'),
              Period(number: 2, start: '08:25', end: '09:10'),
              Period(number: 3, start: '09:30', end: '10:15'),
              Period(number: 4, start: '10:25', end: '11:10'),
            ],
            days: [
              for (var i = 0; i < 5; i++)
                DateTime(monday.year, monday.month, monday.day + i),
            ],
            events: [
              TimetableEvent(
                day: DateTime(2026, 12, 21),
                title: 'Sportovní den',
                allDay: false,
                start: '08:15',
                end: '10:20',
              ),
            ],
            lessons: [
              Lesson(
                id: 'x',
                day: DateTime(2026, 12, 21),
                period: 1,
                subject: 'MAT',
                teacher: 'Vzo',
                room: '101',
              ),
              for (final (p, s, t, r, x) in const [
                (1, 'DEJ', 'Vzo', '101', false),
                (2, 'FYZ', 'Smy', '205', false),
                (3, 'ZEM', 'Nes', '12', true),
                (4, 'TEV', 'Vym', 'těl.', false),
              ])
                Lesson(
                  id: '$p',
                  day: DateTime(2026, 12, 22),
                  period: p,
                  subject: s,
                  teacher: t,
                  room: r,
                  cancelled: x,
                  badges: p == 2 ? const ['Písemka'] : const [],
                ),
            ],
          ),
        ),
      ),
    ];
    await shot(
      t,
      'prehled',
      const DashboardScreen(),
      overrides,
      size: const Size(390, 1560),
    );
    await shot(
      t,
      'prehled-pc',
      const DashboardScreen(),
      overrides,
      size: const Size(1000, 1080),
    );
  });

  for (final n in ['message', 'event']) {
    testWidgets('detail $n', (t) async {
      final d = parseDetail(fixture('synthetic/detail_$n.html'));
      await shot(t, 'detail-$n', DetailScreen(path: '/x/$n', replyHref: '/r'), [
        detailProvider.overrideWith((ref, _) => data(d)),
      ]);
    });
  }
}
