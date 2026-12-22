import 'dart:io';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../dev/dev_dump.dart';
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

/// Odhlášení: best-effort na serveru, pak smazat vše lokální.
Future<void> logout(WidgetRef ref) async {
  ref.read(preloaderProvider).cancel();
  try {
    await ref.read(edooClientProvider).getHtml('/user/logout');
  } catch (_) {
    // přesměrování na login stránku = očekávané
  }
  await ref.read(cookieVaultProvider).clear();
  try {
    await clearWebViewCookies();
  } catch (e) {
    devLog('logout: mazání cookies webview $e');
  }
  await ref.read(localDataProvider).clear();
  ref.read(authProvider.notifier).set(AuthState.loggedOut);
}
