import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

const _channel = MethodChannel('edoo/files');

/// Složka pro otevřené přílohy (sdílí ji FileProvider v Androidu).
Future<Directory> attachmentsDir() async =>
    Directory('${(await getTemporaryDirectory()).path}/edoo-files');

/// Přílohy starší než den; [all] = všechny (odhlášení).
Future<void> cleanAttachments({bool all = false}) async =>
    cleanDirectory(await attachmentsDir(), all: all);

/// Soubor otevřený v jiné aplikaci smazat nejde → příště.
Future<void> cleanDirectory(Directory dir, {bool all = false}) async {
  if (!await dir.exists()) return;
  final limit = DateTime.now().subtract(const Duration(days: 1));
  for (final f in await dir.list().toList()) {
    try {
      if (all || (await f.stat()).modified.isBefore(limit)) {
        await f.delete(recursive: true);
      }
    } on FileSystemException {
      continue;
    }
  }
}

/// Nová vlastní složka pro jeden soubor: stejně pojmenované se nepoperou
/// a rozepsaná kopie otevřená ve Wordu se nepřepíše.
Future<Directory> newAttachmentDir() async {
  final d = Directory(
    '${(await attachmentsDir()).path}/${DateTime.now().microsecondsSinceEpoch}',
  );
  await d.create(recursive: true);
  return d;
}

/// Volný název: „p.zip“, „p (1).zip“, …
File freeFile(Directory dir, String name) {
  final dot = name.lastIndexOf('.');
  final base = dot > 0 ? name.substring(0, dot) : name;
  final ext = dot > 0 ? name.substring(dot) : '';
  var f = File('${dir.path}/$name');
  for (var i = 1; f.existsSync(); i++) {
    f = File('${dir.path}/$base ($i)$ext');
  }
  return f;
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
  final target = freeFile(
    downloads,
    path.split(r'\').last,
  ).path.replaceAll('/', r'\');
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
