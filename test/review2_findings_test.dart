import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:edoo_klient/core/native_files.dart';
import 'package:edoo_klient/core/session/edoo_client.dart';
import 'package:edoo_klient/core/sync/cache_store.dart';
import 'package:edoo_klient/core/sync/cached_resource.dart';
import 'package:edoo_klient/core/sync/fetch_queue.dart';
import 'package:edoo_klient/core/theme.dart';
import 'package:edoo_klient/features/compose/markup.dart';
import 'package:edoo_klient/features/detail/rich_text.dart';
import 'package:edoo_klient/features/inbox/inbox_parser.dart';
import 'package:edoo_klient/features/inbox/inbox_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_adapter.dart';
import 'support/fixtures.dart';
import 'support/memory_vault.dart';

/// Chyby nalezené kontrolou kódu před v0.2.0.
void main() {
  group('formátování tlačítky', () {
    TextEditingValue sel(String t, int a, int b) => TextEditingValue(
      text: t,
      selection: TextSelection(baseOffset: a, extentOffset: b),
    );
    String htmlOf(TextEditingValue v) => textToHtml(v.text);

    test('kombinace na jednom slově se vnoří a zase odeberou', () {
      var v = sel('to slovo je', 3, 8);
      v = toggleWrap(v, '**');
      v = toggleWrap(v, '*');
      expect(htmlOf(v), '<p>to <strong><em>slovo</em></strong> je</p>');
      v = toggleWrap(v, '__');
      expect(htmlOf(v), '<p>to <strong><u><em>slovo</em></u></strong> je</p>');
      v = toggleWrap(v, '**');
      expect(htmlOf(v), '<p>to <u><em>slovo</em></u> je</p>');
      v = toggleWrap(toggleWrap(v, '*'), '__');
      expect(v.text, 'to slovo je');
      expect(v.selection.textInside(v.text), 'slovo');
    });

    test('víc řádků: každý zvlášť, i v seznamu', () {
      final v = toggleWrap(sel('první\n- druhý\n\ntřetí', 0, 20), '**');
      expect(v.text, '**první**\n- **druhý**\n\n**třetí**');
      expect(toggleWrap(v, '**').text, 'první\n- druhý\n\ntřetí');
    });

    test('zapnout, psát, vypnout, psát dál', () {
      var v = toggleWrap(sel('', 0, 0), '**');
      v = sel('**abc**', 5, 5);
      v = toggleWrap(v, '**');
      expect(v.text, '**abc**');
      expect(v.selection.baseOffset, 7);
      v = toggleWrap(v, '**'); // zase zapnout = zpět dovnitř
      expect(v.selection.baseOffset, 5);
      expect(toggleWrap(sel('****', 2, 2), '**').text, '');
    });

    test('kurzor ve slově obalí celé slovo', () {
      expect(toggleWrap(sel('ahoj světe', 7, 7), '*').text, 'ahoj *světe*');
      expect(toggleWrap(sel('ahoj', 1, 3), '*').text, '*ahoj*');
    });

    test('křížení značek nikdy nedá rozbité HTML', () {
      expect(textToHtml('**a *b** c*'), '<p><strong>a *b</strong> c*</p>');
      expect(textToHtml('5*3*2 = 30'), '<p>5*3*2 = 30</p>');
    });
  });

  group('text zprávy', () {
    test('obrázek nesmí provést akci na účtu', () {
      const h = 'skola.edookit.net';
      bool ok(String s) => isSafeImage(Uri.parse('https://$h/').resolve(s), h);
      expect(ok('/handler/download/file1'), isTrue);
      expect(ok('/images/logo.png'), isTrue);
      expect(ok('https://jinde.cz/a.png'), isTrue);
      expect(ok('/overview/updates?do=updates-markAllAsRead'), isFalse);
      expect(ok('/handler/download/file1?do=x-delete'), isFalse);
      expect(ok('/user/logout'), isFalse);
      expect(ok('/messages/detail?message=1'), isFalse);
      expect(ok('http://jinde.cz/a.png'), isFalse);
    });

    testWidgets('tabulka: odkaz funguje; šílené vnoření nespadne', (t) async {
      final tapped = <Uri>[];
      Future<void> show(String s) => t.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildTheme(Brightness.dark),
            home: Scaffold(
              body: SingleChildScrollView(
                child: RichHtml(s, onLink: tapped.add),
              ),
            ),
          ),
        ),
      );
      await show(
        '<table><tr><td><a href="/materials/">klik</a></td>'
        '<td><p>jedna</p><p>dva</p></td></tr></table>'
        '<h2>Nadpis <a href="/x">odkaz</a></h2>',
      );
      await t.tap(find.text('klik', findRichText: true));
      expect(tapped, [Uri.parse('/materials/')]);
      expect(find.text('jedna', findRichText: true), findsOne);

      await show('${'<div>' * 3000}konec${'</div>' * 3000}');
      expect(t.takeException(), isNull);
      expect(find.textContaining('konec', findRichText: true), findsOne);
    });
  });

  group('soubory', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('files'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('stažený soubor nepřepíše jiný se stejným názvem', () {
      expect(freeFile(dir, 'p.zip').path, endsWith('p.zip'));
      File('${dir.path}/p.zip').writeAsStringSync('moje');
      expect(freeFile(dir, 'p.zip').path, endsWith('p (1).zip'));
      File('${dir.path}/p (1).zip').writeAsStringSync('x');
      expect(freeFile(dir, 'p.zip').path, endsWith('p (2).zip'));
    });

    test('zamčený starý soubor nezablokuje úklid ostatních', () async {
      final old = DateTime.now().subtract(const Duration(days: 3));
      final a = File('${dir.path}/a.txt')..writeAsStringSync('a');
      final b = File('${dir.path}/b.txt')..writeAsStringSync('b');
      a.setLastModifiedSync(old);
      b.setLastModifiedSync(old);
      final lock = await a.open(mode: FileMode.append);
      await cleanDirectory(dir); // nesmí vyhodit
      await lock.close();
      expect(b.existsSync(), isFalse);
    });
  });

  group('místní změny a obnova', () {
    late Directory dir;
    late CacheStore cache;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('upd2');
      cache = CacheStore(dir);
    });
    tearDown(() async {
      await cache.flush();
      dir.deleteSync(recursive: true);
    });

    test('změna během stahování → stáhne se znovu', () async {
      var n = 0;
      final gate = Completer<void>();
      final r = CachedResource<int>(
        key: 'k',
        cache: cache,
        queue: FetchQueue(),
        fetch: () async {
          final v = ++n;
          if (v == 2) await gate.future;
          return v == 2 ? 100 : 200 + v;
        },
        toJson: (v) => v,
        fromJson: (j) => j! as int,
      );
      await r.refresh();
      final second = r.refresh(force: true);
      await pumpEventQueue();
      r.update((_) => 7);
      gate.complete();
      await second;
      expect(n, 3);
      expect(r.state.data, 203);
    });

    test('vrácení počká na archivaci; vrácené na webu se zas ukáže', () async {
      final adapter = FakeAdapter();
      final order = <String>[];
      final gate = Completer<void>();
      final repo = InboxRepository(
        _GatedClient(adapter, order, gate),
        FetchQueue(),
        cache,
        now: () => DateTime(2026, 12, 22, 12),
      );
      adapter.on(
        'GET',
        '/overview/updates',
        (_) => FakeReply(200, fixture('synthetic/inbox.html')),
      );
      await repo.received.refresh();
      final item = parseInbox(fixture('synthetic/inbox.html')).first;
      final a = repo.archiveItem(item);
      final b = repo.unarchive(item);
      await pumpEventQueue();
      expect(order, ['archive']);
      gate.complete();
      await Future.wait([a, b]);
      expect(order, ['archive', 'unarchive']);
      expect(repo.received.state.data!.map((i) => i.key), contains(item.key));
    });

    test('archivovaná položka se neskrývá navždy', () async {
      var now = DateTime(2026, 12, 22, 12);
      final adapter = FakeAdapter()
        ..on(
          'GET',
          '/overview/updates',
          (_) => FakeReply(200, fixture('synthetic/inbox.html')),
        );
      final repo = InboxRepository(
        _GatedClient(adapter, [], Completer()..complete()),
        FetchQueue(),
        cache,
        now: () => now,
      );
      await repo.received.refresh();
      final item = repo.received.state.data!.first;
      await repo.archiveItem(item);
      // Server archivaci ještě nepromítl.
      await repo.received.refresh(force: true);
      expect(repo.received.state.data!.any((i) => i.key == item.key), isFalse);
      now = now.add(const Duration(minutes: 3));
      await repo.received.refresh(force: true);
      expect(repo.received.state.data!.any((i) => i.key == item.key), isTrue);
    });
  });
}

/// Akce čekají na [gate] a zapisují pořadí.
class _GatedClient extends EdooClient {
  _GatedClient(FakeAdapter a, this.order, this.gate)
    : super(
        host: 'skola.edookit.net',
        vault: MemoryCookieVault(),
        dio: Dio()..httpClientAdapter = a,
        retryDelays: const [],
      );
  final List<String> order;
  final Completer<void> gate;

  @override
  Future<String?> act(String p) async {
    order.add(p.split('do=updates-').last);
    await gate.future;
    return null;
  }
}
