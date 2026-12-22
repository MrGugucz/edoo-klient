import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/native_files.dart';
import '../../core/providers.dart';
import '../../core/session/edoo_client.dart';
import '../../dev/dev_dump.dart';
import '../shell/native_routes.dart';
import '../shell/page_url.dart';

/// Stáhne přílohu s přihlášením a otevře ji v příslušné aplikaci.
Future<void> openAttachment(
  BuildContext context,
  WidgetRef ref,
  Uri url, {
  String? name,
  String? mime,
}) async {
  final bar = ScaffoldMessenger.of(context);
  final client = ref.read(edooClientProvider);
  final expired = ref.read(sessionExpiredProvider.notifier);
  void say(String s) => bar
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(s)));
  say('Stahuji soubor…');
  try {
    await cleanAttachments();
    final last = url.pathSegments.where((s) => s.isNotEmpty).lastOrNull;
    var safe = safeFileName(name ?? last);
    // Průzkumník bere čárku v příkazu jako oddělovač.
    if (Platform.isWindows) safe = safe.replaceAll(RegExp('[,;]'), '_');
    final f = File('${(await newAttachmentDir()).path}/$safe');
    await client.download(url, f);
    switch (await openFile(f, mime)) {
      case OpenResult.opened:
        bar.hideCurrentSnackBar();
      case OpenResult.saved:
        say('Uloženo do složky Stažené soubory');
      case OpenResult.noApp:
        say('V telefonu není aplikace, která tento soubor otevře');
    }
  } on SessionExpiredException {
    expired.set(true);
    say('Přihlášení vypršelo, zkus to za chvíli znovu');
  } catch (e) {
    devLog('příloha: $e');
    say('Soubor se nepodařilo stáhnout');
  }
}

/// Odkaz z textu: stránky školy v aplikaci, ostatní v prohlížeči.
void openAnyLink(BuildContext context, WidgetRef ref, Uri link) {
  final host = ref.read(edooClientProvider).host;
  final u = Uri.parse('https://$host').resolveUri(link);
  if (u.host != host) {
    openLink(u);
  } else if (u.path.startsWith('/handler/download/')) {
    openAttachment(context, ref, u);
  } else {
    openEdooPath(
      context,
      u.path + (u.hasQuery ? '?${u.query}' : ''),
      'Edookit',
    );
  }
}
