import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/session/cookie_vault.dart';
import '../core/session/edoo_client.dart';
import '../features/shell/page_url.dart';

String? get _dumpDir {
  if (!kDebugMode) return null;
  final d = Platform.environment['EDOO_DUMP_DIR'];
  return (d == null || d.isEmpty) ? null : d;
}

/// Jen v debug režimu s EDOO_DUMP_DIR: připíše řádek do app_debug.log.
void devLog(String msg) {
  final dir = _dumpDir;
  debugPrint(msg);
  if (dir == null) return;
  File('$dir/app_debug.log').writeAsStringSync(
    '${DateTime.now().toIso8601String()} $msg\n',
    mode: FileMode.append,
  );
}

/// Jen v debug režimu: uloží surové HTML stránek pro testovací vzorky.
/// Spouští se nastavením proměnné prostředí EDOO_DUMP_DIR.
Future<void> devDumpIfRequested(EdooClient c) async {
  final dir = _dumpDir;
  if (dir == null) return;
  try {
    final cookies = await c.vault.load();
    devLog(
      'DevDump: start, cookies: ${cookies.map((x) => '${x.name}@${x.domain}').join(', ')}',
    );
    await Directory(dir).create(recursive: true);
    Future<void> save(String name, String path) async {
      final html = await c.getHtml(path);
      await File('$dir/$name').writeAsString(html);
      devLog('DevDump: $name (${html.length} B)');
    }

    // EDOO_DUMP_PATHS="jmeno=/cesta;jmeno2=/cesta2" → jen tyto stránky.
    final only = Platform.environment['EDOO_DUMP_PATHS'];
    if (only != null && only.isNotEmpty) {
      for (final item in only.split(';')) {
        final i = item.indexOf('=');
        final name = item.substring(0, i), path = item.substring(i + 1);
        // Nikdy nestahovat odkaz, který na účtu něco provede.
        if (!isRepeatable(Uri.parse('https://${c.host}$path'), host: c.host)) {
          devLog('DevDump: $name přeskočeno, adresa provádí akci');
          continue;
        }
        try {
          await save('$name.html', path);
        } catch (e) {
          devLog('DevDump: $name selhalo $e');
        }
      }
      devLog('DevDump: hotovo');
      return;
    }

    await save('dashboard.html', '/');
    await c.getHtml('/timetable/?do=familyTimetable-resetFilter');
    await save('timetable_week.html', '/timetable/');
    await save(
      'timetable_week_empty.html',
      '/timetable/?familyTimetable-value=14&do=familyTimetable-changeFilter',
    );
    await c.getHtml('/timetable/?do=familyTimetable-resetFilter');
    // Týden s akcemi („Událost …“) a jinými typy dlaždic (30. 11. 2026).
    await save(
      'timetable_week_events.html',
      '/timetable/?familyTimetable-value=-14&do=familyTimetable-changeFilter',
    );
    await c.getHtml('/timetable/?do=familyTimetable-resetFilter');
    await save('evaluation_subjects.html', '/evaluation/');
    await save('evaluation_listing.html', '/evaluation/listing');
    devLog('DevDump: hotovo');
  } catch (e, st) {
    devLog('DevDump: CHYBA $e\n$st');
  }
}

/// Jen v debug režimu s EDOO_EXPIRE=1: zneplatní uložené cookies, aby šlo
/// vyzkoušet obnovu přihlášení bez čekání na vypršení.
Future<void> devExpireSessionIfRequested(CookieVault vault) async {
  if (!kDebugMode || Platform.environment['EDOO_EXPIRE'] != '1') return;
  await vault.save([
    for (final c in await vault.load())
      StoredCookie(name: c.name, value: 'expired', domain: c.domain),
  ]);
  devLog('dev: cookies zneplatněny');
}
