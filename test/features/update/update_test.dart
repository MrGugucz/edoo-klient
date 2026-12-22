import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:edoo_klient/core/theme.dart';
import 'package:edoo_klient/features/update/update_banner.dart';
import 'package:edoo_klient/features/update/update_checker.dart';
import 'package:edoo_klient/features/update/update_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_adapter.dart';

const base = 'https://github.com/MrGugucz/edoo-klient/releases/download';

Map<String, Object?> release(
  String tag, {
  bool prerelease = false,
  bool draft = false,
  String? digest = 'sha256:aa',
  String? urlBase,
}) {
  final v = tag.substring(1);
  Map<String, Object?> asset(String name) => {
    'name': name,
    'size': 3,
    'digest': digest,
    'browser_download_url': '${urlBase ?? base}/$tag/$name',
  };
  return {
    'tag_name': tag,
    'prerelease': prerelease,
    'draft': draft,
    'assets': [
      asset('edoo-klient-$v-windows.zip'),
      asset('edoo-klient-$v-setup.exe'),
      asset('edoo-klient-$v.apk'),
    ],
  };
}

void main() {
  group('porovnání verzí', () {
    test('čísla se porovnávají jako čísla', () {
      expect(isNewer('0.2.0', '0.1.9'), isTrue);
      expect(isNewer('0.1.0', '0.1.0'), isFalse);
      expect(isNewer('v0.10.0', '0.9.1'), isTrue);
      expect(isNewer('0.1.9', '0.2.0'), isFalse);
    });

    test('bety: 4 < 10 < hotová verze', () {
      expect(isNewer('0.1.0-beta.10', '0.1.0-beta.4'), isTrue);
      expect(isNewer('0.1.0', '0.1.0-beta.10'), isTrue);
      expect(isNewer('0.1.0-beta.10', '0.1.0'), isFalse);
    });

    test('nesmyslná verze nikdy není novější', () {
      expect(isNewer('něco', '0.1.0'), isFalse);
      expect(isNewer('0.2.0', ''), isFalse);
    });
  });

  group('výběr aktualizace', () {
    UpdateInfo? pick(List<Object?> r, String current, {bool android = true}) =>
        pickUpdate(r, currentVersion: current, android: android);

    test('soubor podle systému', () {
      final r = [release('v0.2.0')];
      expect(pick(r, '0.1.0')!.fileName, 'edoo-klient-0.2.0.apk');
      expect(
        pick(r, '0.1.0', android: false)!.fileName,
        'edoo-klient-0.2.0-setup.exe',
      );
    });

    test('hotová verze nenabízí bety, beta ano', () {
      final r = [release('v0.3.0-beta.1', prerelease: true), release('v0.2.0')];
      expect(pick(r, '0.1.0')!.version, '0.2.0');
      expect(pick(r, '0.2.0'), isNull);
      expect(pick(r, '0.2.0-beta.9')!.version, '0.3.0-beta.1');
    });

    test('nejnovější bez ohledu na pořadí, koncepty se přeskočí', () {
      final r = [
        release('v0.2.0'),
        release('v0.4.0', draft: true),
        release('v0.3.0'),
      ];
      expect(pick(r, '0.1.0')!.version, '0.3.0');
    });

    test('bez otisku nebo z cizí adresy se nenabídne', () {
      expect(pick([release('v0.2.0', digest: null)], '0.1.0'), isNull);
      expect(
        pick([release('v0.2.0', urlBase: 'https://example.com')], '0.1.0'),
        isNull,
      );
    });
  });

  group('stažení', () {
    late Directory dir;
    late FakeAdapter adapter;
    late Dio dio;
    const body = 'obsah instalátoru';
    final good = sha256.convert(utf8.encode(body)).toString();

    setUp(() {
      dir = Directory.systemTemp.createTempSync('upd');
      adapter = FakeAdapter()
        ..on(
          'GET',
          '/MrGugucz/edoo-klient/releases/download/v0.2.0/x.apk',
          (_) => FakeReply(200, body),
        );
      dio = Dio()..httpClientAdapter = adapter;
    });
    tearDown(() => dir.deleteSync(recursive: true));

    UpdateInfo info(String sha) => UpdateInfo(
      version: '0.2.0',
      fileName: 'x.apk',
      url: Uri.parse('$base/v0.2.0/x.apk'),
      size: body.length,
      sha256: sha,
    );

    test('správný otisk → soubor; podruhé se nestahuje', () async {
      final f = await downloadUpdate(info(good), dir: dir, dio: dio);
      expect(await f.readAsString(), body);
      await downloadUpdate(info(good), dir: dir, dio: dio);
      expect(adapter.log, hasLength(1));
    });

    test('jiný otisk → chyba a soubor nezůstane', () async {
      await expectLater(
        downloadUpdate(info('00'), dir: dir, dio: dio),
        throwsA(isA<UpdateException>()),
      );
      expect(dir.listSync(), isEmpty);
    });
  });

  group('banner', () {
    final info = UpdateInfo(
      version: '0.2.0',
      fileName: 'x.apk',
      url: Uri.parse('$base/v0.2.0/x.apk'),
      size: 3,
      sha256: 'aa',
    );

    Future<List<String>> pump(
      WidgetTester t, {
      Future<File> Function()? download,
      Object? checkError,
      UpdateInfo? found,
    }) async {
      final log = <String>[];
      t.view.physicalSize = const Size(375, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            updateServiceProvider.overrideWithValue(
              UpdateService(
                currentVersion: '0.1.0',
                check: () async {
                  log.add('check');
                  if (checkError != null) throw checkError;
                  return found;
                },
                download: (_, _) async {
                  log.add('download');
                  return download == null ? File('x.apk') : await download();
                },
                install: (_) async => log.add('install'),
              ),
            ),
          ],
          child: MaterialApp(
            theme: buildTheme(Brightness.dark),
            home: Consumer(
              builder: (_, ref, _) => Scaffold(
                body: TextButton(
                  onPressed: () =>
                      ref.read(updateProvider.notifier).checkIfDue(),
                  child: const Text('zkontrolovat'),
                ),
                bottomNavigationBar: const UpdateBanner(),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('zkontrolovat'));
      await t.pumpAndSettle();
      return log;
    }

    testWidgets('nová verze → nabídka → stažení a instalace', (t) async {
      final log = await pump(t, found: info);
      expect(find.text('Je dostupná verze 0.2.0'), findsOneWidget);
      await t.tap(find.text('Aktualizovat'));
      await t.pumpAndSettle();
      expect(log, ['check', 'download', 'install']);
      expect(t.takeException(), isNull);
    });

    testWidgets('Později banner schová; kontroluje se jen jednou denně', (
      t,
    ) async {
      final log = await pump(t, found: info);
      await t.tap(find.byTooltip('Později'));
      await t.pumpAndSettle();
      expect(find.textContaining('Je dostupná'), findsNothing);
      await t.tap(find.text('zkontrolovat'));
      await t.pumpAndSettle();
      expect(log, ['check']);
    });

    testWidgets('chyba stahování → hláška a Zkusit znovu', (t) async {
      final log = await pump(
        t,
        found: info,
        download: () async => throw const UpdateException('x'),
      );
      await t.tap(find.text('Aktualizovat'));
      await t.pumpAndSettle();
      expect(find.text('Aktualizace se nepovedla'), findsOneWidget);
      await t.tap(find.text('Zkusit znovu'));
      await t.pumpAndSettle();
      expect(log, ['check', 'download', 'download']);
    });

    testWidgets('selhání automatické kontroly uživatele neruší', (t) async {
      await pump(t, checkError: const SocketException('x'));
      expect(find.byType(FilledButton), findsNothing);
      expect(t.takeException(), isNull);
    });
  });
}
