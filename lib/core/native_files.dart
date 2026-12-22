import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

const _channel = MethodChannel('edoo/files');

/// Složka pro otevřené přílohy (sdílí ji FileProvider v Androidu).
Future<Directory> attachmentsDir() async =>
    Directory('${(await getTemporaryDirectory()).path}/edoo-files');

/// Přílohy starší než den; [all] = všechny (odhlášení).
Future<void> cleanAttachments({bool all = false}) async {
  final dir = await attachmentsDir();
  if (!await dir.exists()) return;
  final limit = DateTime.now().subtract(const Duration(days: 1));
  await for (final f in dir.list()) {
    if (all || (await f.stat()).modified.isBefore(limit)) {
      await f.delete(recursive: true);
    }
  }
}

/// Android: otevře soubor v jiné aplikaci (prohlížeč PDF, Word…).
/// Vrací false, když žádná vhodná není.
Future<bool> openFile(File f, String? mime) async =>
    await _channel.invokeMethod<bool>('open', {'path': f.path, 'mime': mime}) ??
    false;

/// Android: `mailto:` a `tel:` odkazy v příslušné aplikaci.
Future<bool> openLink(Uri u) async =>
    await _channel.invokeMethod<bool>('link', '$u') ?? false;
