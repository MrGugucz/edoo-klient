import 'dart:io';

import 'package:edoo_klient/core/providers.dart';
import 'package:edoo_klient/core/settings.dart';
import 'package:edoo_klient/core/sync/cached_resource.dart';
import 'package:edoo_klient/core/theme.dart';
import 'package:edoo_klient/features/grades/grades_parser.dart';
import 'package:edoo_klient/features/grades/grades_repository.dart';
import 'package:edoo_klient/features/grades/grades_screen.dart';
import 'package:edoo_klient/features/timetable/timetable_parser.dart';
import 'package:edoo_klient/features/timetable/timetable_providers.dart';
import 'package:edoo_klient/features/timetable/timetable_repository.dart';
import 'package:edoo_klient/features/timetable/timetable_screen.dart';
import 'package:edoo_klient/core/session/edoo_client.dart';
import 'package:edoo_klient/core/sync/cache_store.dart';
import 'package:edoo_klient/core/sync/fetch_queue.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fixtures.dart';
import '../support/memory_vault.dart';

/// Obrazovky se musí vykreslit bez výjimek a přetečení na telefonu i desktopu
/// (v release buildu by výjimka znamenala šedou plochu).
void main() {
  final sizes = {
    'telefon': const Size(375, 800),
    'desktop': const Size(1280, 800),
  };
  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  // Chyby vykreslení se sbírají i s místem v kódu (overflow hlásí řádek
  // widgetu); před každým expect se vrací původní obsluha.
  final errors = <String>[];
  FlutterExceptionHandler? old;
  void capture() {
    old = FlutterError.onError;
    FlutterError.onError = (d) => errors.add(
      d
          .toString()
          .split('\n')
          .where(
            (l) =>
                l.contains('overflowed') ||
                l.contains('lib/') ||
                l.contains('Exception'),
          )
          .take(6)
          .join('\n'),
    );
  }

  void check() {
    FlutterError.onError = old;
    final e = [...errors];
    errors.clear();
    expect(e, isEmpty, reason: e.join('\n---\n'));
  }

  Future<void> pump(
    WidgetTester t,
    Size size,
    Widget screen,
    List overrides,
  ) async {
    capture();
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          cacheDirProvider.overrideWithValue(
            Directory.systemTemp.createTempSync('layout_cache'),
          ),
          ...overrides.cast(),
        ],
        child: MaterialApp(theme: buildTheme(Brightness.dark), home: screen),
      ),
    );
    await t.pump(const Duration(milliseconds: 500));
  }

  for (final e in sizes.entries) {
    testWidgets('Hodnocení – ${e.key}', (t) async {
      final listing = parseListing(fixture('evaluation_listing.html'));
      final data = GradesData(
        mergeListing(
          parseSubjects(fixture('evaluation_subjects.html')),
          listing,
        ),
        listing,
      );
      await pump(t, e.value, const GradesScreen(), [
        gradesProvider.overrideWith(
          (ref) => Stream.value(
            ResourceState(data: data, fetchedAt: DateTime.now()),
          ),
        ),
      ]);
      check();
      expect(find.text('ČJL - Český jazyk a literatura'), findsOneWidget);
      capture();
      await t.tap(find.text('ČJL - Český jazyk a literatura'));
      await t.pumpAndSettle();
      check();
      expect(find.text('Přidat známku'), findsOneWidget);
      capture();
      await t.tap(find.text('Výpis'));
      await t.pumpAndSettle();
      check();
      expect(find.text('Zásobování'), findsWidgets);
    });

    testWidgets('Rozvrh – ${e.key}', (t) async {
      final dir = Directory.systemTemp.createTempSync('tt_layout');
      addTearDown(() => dir.deleteSync(recursive: true));
      final week = parseTimetableWeek(
        fixture('timetable_week.html'),
        expectedMonday: DateTime(2026, 12, 14),
      );
      final repo = TimetableRepository(
        EdooClient(host: 'skola.edookit.net', vault: MemoryCookieVault()),
        FetchQueue(),
        CacheStore(dir),
        now: () => DateTime(2026, 12, 17),
        idleReset: null,
      );
      await pump(t, e.value, const TimetableScreen(), [
        timetableRepositoryProvider.overrideWithValue(repo),
        timetablePreloadProvider.overrideWith((ref) async {}),
        timetableWeekProvider.overrideWith(
          (ref, offset) => Stream.value(
            ResourceState(data: week, fetchedAt: DateTime.now()),
          ),
        ),
      ]);
      check();
      expect(find.text('Tento týden'), findsOneWidget);
      capture();
      await t.tap(
        find.byTooltip(e.key == 'telefon' ? 'Týdenní pohled' : 'Denní pohled'),
      );
      await t.pumpAndSettle();
      check();
    });
  }
}
