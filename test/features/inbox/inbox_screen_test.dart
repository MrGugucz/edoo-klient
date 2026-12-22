import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:edoo_klient/core/providers.dart';
import 'package:edoo_klient/core/session/edoo_client.dart';
import 'package:edoo_klient/core/settings.dart';
import 'package:edoo_klient/core/sync/cache_store.dart';
import 'package:edoo_klient/core/sync/fetch_queue.dart';
import 'package:edoo_klient/core/theme.dart';
import 'package:edoo_klient/features/inbox/inbox_models.dart';
import 'package:edoo_klient/features/inbox/inbox_parser.dart';
import 'package:edoo_klient/features/inbox/inbox_repository.dart';
import 'package:edoo_klient/features/inbox/inbox_screen.dart';
import 'package:edoo_klient/features/shell/native_routes.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_adapter.dart';
import '../../support/fixtures.dart';
import '../../support/memory_vault.dart';

String action(String id, String table, String what) =>
    '/overview/updates?updates-objectId=$id'
    '&updates-objectTable=datatemplate.$table&do=updates-$what';

void main() {
  late Directory dir;
  late FakeAdapter adapter;
  late InboxRepository repo;
  late CacheStore cache;
  late List<InboxItem> items;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('inbox');
    adapter = FakeAdapter()
      ..on(
        'GET',
        '/overview/updates',
        (_) => FakeReply(200, fixture('synthetic/inbox.html')),
      );
    repo = InboxRepository(
      EdooClient(
        host: 'skola.edookit.net',
        vault: MemoryCookieVault(),
        dio: Dio()..httpClientAdapter = adapter,
        retryDelays: const [],
      ),
      FetchQueue(),
      cache = CacheStore(dir),
    );
    items = parseInbox(fixture('synthetic/inbox.html'));
  });
  tearDown(() async {
    // Zápis z widget testu běží v testovacím čase a nemusí doběhnout.
    await cache.flush().timeout(
      const Duration(milliseconds: 300),
      onTimeout: () {},
    );
    try {
      dir.deleteSync(recursive: true);
    } on FileSystemException {
      // uklidí systém
    }
  });

  FakeReply ok(RequestOptions _) => FakeReply(200, loggedInStub);
  List<String> ids(InboxRepository r) => [
    for (final i in r.received.state.data ?? const <InboxItem>[]) i.objectId,
  ];

  group('akce', () {
    test('archivace: hned zmizí a zavolá přesně jednu adresu', () async {
      await repo.received.refresh();
      final gate = Completer<void>();
      final path = action('202', 'assignment', 'archive');
      adapter.on('GET', path, ok);
      final done = repo.archiveItem(items[1]).whenComplete(gate.complete);
      await pumpEventQueue(times: 1);
      expect(ids(repo), isNot(contains('202')));
      await done;
      expect(
        adapter.log.where((o) => o.uri.query.contains('do=')).map((o) {
          return '${o.uri.path}?${o.uri.query}';
        }),
        [path],
      );
    });

    test('chyba archivace: položka se vrátí na své místo', () async {
      await repo.received.refresh();
      adapter.on(
        'GET',
        action('202', 'assignment', 'archive'),
        (_) => throw const SocketException('x'),
      );
      await expectLater(repo.archiveItem(items[1]), throwsA(anything));
      expect(ids(repo), ['101', '202', '303', '404', '505', '606']);
    });

    test('vrácení z archivu a připnutí', () async {
      await repo.received.refresh();
      adapter
        ..on('GET', action('101', 'message', 'archive'), ok)
        ..on('GET', action('101', 'message', 'unarchive'), ok)
        ..on('GET', action('303', 'assignment', 'star'), ok);
      await repo.archiveItem(items[0]);
      await repo.unarchive(items[0]);
      expect(ids(repo), contains('101'));
      await repo.star(items[2], true);
      expect(
        repo.received.state.data!
            .singleWhere((i) => i.objectId == '303')
            .starred,
        isTrue,
      );
    });

    test('dvě rychlé akce se nepřepíšou', () async {
      await repo.received.refresh();
      adapter
        ..on('GET', action('101', 'message', 'archive'), ok)
        ..on('GET', action('505', 'event', 'archive'), ok);
      await Future.wait([
        repo.archiveItem(items[0]),
        repo.archiveItem(items[4]),
      ]);
      expect(ids(repo), ['202', '303', '404', '606']);
    });

    test('vše přečtené', () async {
      await repo.received.refresh();
      adapter.on('GET', '/overview/updates?do=updates-markAllAsRead', ok);
      await repo.markAllRead();
      expect(repo.received.state.data!.any((i) => i.unread), isFalse);
    });
  });

  test('odkaz s akcí se nikdy neotevře nativně (mohl by se zopakovat)', () {
    expect(nativeRouteFor('/messages/detail?message=1'), isNotNull);
    expect(
      nativeRouteFor('/messages/detail?messageDetail-objectId=1&do=x-archive'),
      isNull,
    );
  });

  group('obrazovka', () {
    // Cache čte skutečný disk, proto střídat skutečný a testovací čas.
    Future<void> settle(WidgetTester t) async {
      for (var i = 0; i < 14; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 8)),
        );
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> pump(WidgetTester t) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      t.view.physicalSize = const Size(375, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.runAsync(() => repo.received.refresh());
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            cacheDirProvider.overrideWithValue(dir),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 22, 12)),
            inboxRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: buildTheme(Brightness.dark),
            home: const InboxScreen(),
          ),
        ),
      );
      await settle(t);
    }

    testWidgets('seznam, filtr s počtem a hledání', (t) async {
      await pump(t);
      expect(t.takeException(), isNull);
      expect(find.text('Výlet do hor'), findsOne);
      expect(find.text('Přijaté'), findsOne);
      expect(find.text('Zobrazit vše (1/6)', findRichText: true), findsOne);

      await t.tap(find.byKey(const Key('filter')));
      await settle(t);
      await t.tap(find.text('Písemky, zkoušení (1)', findRichText: true));
      await settle(t);
      expect(find.text('FYZ - 1.X: Kmitání'), findsOne);
      expect(find.text('Ing. Bohuslav Smyšlený, 21. 12. 2026, 9:48'), findsOne);
      expect(find.text('Výlet do hor'), findsNothing);
      expect(find.byTooltip('Odepnout'), findsOne); // je připnutá

      await t.tap(find.byTooltip('Hledat'));
      await settle(t);
      await t.enterText(find.byType(TextField), 'vzorova');
      await settle(t);
      expect(find.text('Nic tu není'), findsOne);
      await t.tap(find.byKey(const Key('filter')));
      await settle(t);
      await t.tap(find.text('Zobrazit vše (1/6)', findRichText: true).last);
      await settle(t);
      expect(find.text('Výlet do hor'), findsOne); // odesílatel Vzorová
      expect(find.text('Sportovní den'), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('potažením archivovat a vrátit zpět', (t) async {
      adapter
        ..on('GET', action('101', 'message', 'archive'), ok)
        ..on('GET', action('101', 'message', 'unarchive'), ok);
      await pump(t);
      await t.drag(find.text('Výlet do hor'), const Offset(-360, 0));
      await settle(t);
      expect(find.text('Výlet do hor'), findsNothing);
      expect(find.text('Archivováno'), findsOne);
      await t.tap(find.text('Vrátit zpět'));
      await settle(t);
      // Vrátí se na své místo podle data, tedy níž v seznamu.
      await t.dragUntilVisible(
        find.text('Výlet do hor'),
        find.byType(ListView),
        const Offset(0, -200),
      );
      expect(find.text('Výlet do hor'), findsOne);
      expect(t.takeException(), isNull);
    });
  });
}
