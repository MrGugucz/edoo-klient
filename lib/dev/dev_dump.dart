import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/session/edoo_client.dart';

/// Jen v debug režimu: uloží surové HTML stránek pro testovací vzorky.
/// Spouští se nastavením proměnné prostředí EDOO_DUMP_DIR.
Future<void> devDumpIfRequested(EdooClient c) async {
  if (!kDebugMode) return;
  final dir = Platform.environment['EDOO_DUMP_DIR'];
  if (dir == null || dir.isEmpty) return;
  await Directory(dir).create(recursive: true);
  Future<void> save(String name, String path) async {
    final html = await c.getHtml(path);
    await File('$dir/$name').writeAsString(html);
    debugPrint('DevDump: $name (${html.length} B)');
  }

  await save('dashboard.html', '/');
  await c.getHtml('/timetable/?do=familyTimetable-resetFilter');
  await save('timetable_week.html', '/timetable/');
  await save('timetable_week_empty.html',
      '/timetable/?familyTimetable-value=7&do=familyTimetable-changeFilter');
  await c.getHtml('/timetable/?do=familyTimetable-resetFilter');
  await save('evaluation_subjects.html', '/evaluation/');
  await save('evaluation_listing.html', '/evaluation/listing');
  debugPrint('DevDump: hotovo');
}
