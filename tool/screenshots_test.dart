// Náhledy obrazovek s vymyšlenými daty (není součást běžných testů):
//   flutter test tool/screenshots_test.dart
// Obrázky vzniknou ve složce z proměnné EDOO_SHOTS (výchozí build/shots).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:edoo_klient/core/providers.dart';
import 'package:edoo_klient/core/settings.dart';
import 'package:edoo_klient/core/sync/cached_resource.dart';
import 'package:edoo_klient/core/theme.dart';
import 'package:edoo_klient/features/detail/detail_parser.dart';
import 'package:edoo_klient/features/detail/detail_screen.dart';
import 'package:edoo_klient/features/detail/rich_text.dart';
import 'package:edoo_klient/features/inbox/inbox_parser.dart';
import 'package:edoo_klient/features/inbox/inbox_repository.dart';
import 'package:edoo_klient/features/inbox/inbox_screen.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test/support/fixtures.dart';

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

  for (final n in ['message', 'event']) {
    testWidgets('detail $n', (t) async {
      final d = parseDetail(fixture('synthetic/detail_$n.html'));
      await shot(t, 'detail-$n', DetailScreen(path: '/x/$n', replyHref: '/r'), [
        detailProvider.overrideWith((ref, _) => data(d)),
      ]);
    });
  }
}
