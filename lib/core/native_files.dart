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

enum OpenResult { opened, saved, noApp }

/// Přípony, které je bezpečné otevřít rovnou (nic nespouštějí).
const _viewable = {
  'pdf', 'png', 'jpg', 'jpeg', 'gif', 'webp', 'txt', 'rtf', 'csv', //
  'doc', 'docx', 'odt', 'xls', 'xlsx', 'ods', 'ppt', 'pptx', 'odp',
  'mp3', 'm4a', 'wav', 'mp4', 'mov',
};

/// Otevře soubor v příslušné aplikaci. Na Windows se jiné typy (programy,
/// archivy…) jen uloží do Stažených souborů a ukážou ve složce.
Future<OpenResult> openFile(File f, String? mime) async {
  if (Platform.isAndroid) {
    final ok = await _channel.invokeMethod<bool>('open', {
      'path': f.path,
      'mime': mime,
    });
    return ok ?? false ? OpenResult.opened : OpenResult.noApp;
  }
  final path = f.path.replaceAll('/', r'\');
  if (_viewable.contains(path.split('.').last.toLowerCase())) {
    await Process.start('explorer.exe', [path]);
    return OpenResult.opened;
  }
  final downloads = await getDownloadsDirectory() ?? f.parent;
  final target = '${downloads.path}\\${path.split(r'\').last}';
  await f.copy(target);
  await Process.start('explorer.exe', ['/select,', target]);
  return OpenResult.saved;
}

/// Web v prohlížeči, `mailto:` a `tel:` v příslušné aplikaci.
Future<bool> openLink(Uri u) async {
  if (!const {'http', 'https', 'mailto', 'tel'}.contains(u.scheme)) {
    return false;
  }
  if (Platform.isAndroid) {
    return await _channel.invokeMethod<bool>('link', '$u') ?? false;
  }
  await Process.start('rundll32.exe', ['url.dll,FileProtocolHandler', '$u']);
  return true;
}
