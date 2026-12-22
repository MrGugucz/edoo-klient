import 'dart:io';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/native_files.dart';
import '../../core/providers.dart';
import '../../dev/dev_dump.dart';
import '../compose/compose_screen.dart' show draftStoreProvider;
import '../grades/grades_repository.dart';
import '../preload.dart';

/// Smaže cookies všech webview (Edookit i Plus4U), jinak by další
/// přihlášení proběhlo automaticky pod stejným účtem.
Future<void> clearWebViewCookies() async {
  if (!Platform.isWindows) {
    await CookieManager.instance().deleteAllCookies();
    return;
  }
  // CookieManager pluginu na Windows padá – smazat přes DevTools protokol.
  final headless = HeadlessInAppWebView(
    initialUrlRequest: URLRequest(url: WebUri('about:blank')),
  );
  await headless.run();
  try {
    await headless.webViewController?.callDevToolsProtocolMethod(
      methodName: 'Network.clearBrowserCookies',
    );
  } finally {
    await headless.dispose();
  }
}

/// Webview a stažené přílohy (v testech nahrazené).
final webDataCleanerProvider = Provider<Future<void> Function()>(
  (ref) => () async {
    await clearWebViewCookies();
    await cleanAttachments(all: true);
  },
);

/// Odhlášení: best-effort na serveru, pak smazat vše lokální. Během něj
/// (`loggingOut`) nic nestahuje a vypršení session se ignoruje, jinak by
/// se aplikace mohla sama přihlásit zpátky.
final logoutProvider = Provider<Future<void> Function()>(
  (ref) => () async {
    Future<void> step(String name, Future<void> Function() f) async {
      try {
        await f();
      } catch (e) {
        devLog('logout: $name $e');
      }
    }

    final auth = ref.read(authProvider.notifier)..set(AuthState.loggingOut);
    ref.read(preloaderProvider).cancel();
    ref.read(fetchQueueProvider)
      ..pause()
      ..clear();
    // Přesměrování na přihlášení = očekávaný výsledek.
    await step(
      'server',
      () => ref.read(edooClientProvider).getHtml('/user/logout'),
    );
    await step('cookies', () => ref.read(cookieVaultProvider).clear());
    await step('webview', ref.read(webDataCleanerProvider));
    await step('známky', () => ref.read(customGradesProvider.notifier).clear());
    await step('koncepty', () => ref.read(draftStoreProvider).clear());
    await step('data', () => ref.read(localDataProvider).clear());
    ref.read(sessionExpiredProvider.notifier).set(false);
    auth.set(AuthState.loggedOut);
  },
);
