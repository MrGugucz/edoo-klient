import 'dart:async';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/session/cookie_vault.dart';
import 'login_detector.dart';

/// Převezme cookies školy z webview do vaultu.
Future<int> _captureCookies(String host, CookieVault vault) async {
  final cookies =
      await CookieManager.instance().getCookies(url: WebUri('https://$host/'));
  await vault.save(cookies
      .map((c) => StoredCookie(
            name: c.name,
            value: '${c.value}',
            domain: c.domain ?? host,
            path: c.path ?? '/',
            expires: c.expiresDate == null
                ? null
                : DateTime.fromMillisecondsSinceEpoch(c.expiresDate!),
            httpOnly: c.isHttpOnly ?? false,
            secure: c.isSecure ?? false,
          ))
      .toList());
  final ua = await InAppWebViewController.getDefaultUserAgent();
  await vault.setUserAgent(ua);
  return cookies.length;
}

/// Před otevřením webview nastaví cookies z vaultu (aby web znal session).
Future<void> pushVaultToWebView(String host, CookieVault vault) async {
  final cm = CookieManager.instance();
  for (final c in await vault.load()) {
    await cm.setCookie(
      url: WebUri('https://$host/'),
      name: c.name,
      value: c.value,
      path: c.path,
      isHttpOnly: c.httpOnly,
      isSecure: c.secure,
    );
  }
}

Future<bool> _isLoggedIn(InAppWebViewController c, WebUri? url, String host) async {
  if (url == null || url.host != host) return false;
  final html = await c.evaluateJavascript(
      source: 'document.documentElement.outerHTML');
  return html is String && isLoggedInPage(html);
}

/// Přihlášení přes Plus4U (včetně 2FA) ve webview. Vrací true po úspěchu.
/// [silent] zkusí neviditelně obnovit session (Plus4U si často pamatuje
/// přihlášení) s časovým limitem 10 s.
Future<bool> showLoginWebView(BuildContext context,
    {required String host,
    required CookieVault vault,
    bool silent = false}) async {
  if (silent) return _silentLogin(host, vault);
  final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => _LoginWebViewPage(host: host, vault: vault),
  ));
  return ok ?? false;
}

Future<bool> _silentLogin(String host, CookieVault vault) async {
  final done = Completer<bool>();
  final headless = HeadlessInAppWebView(
    initialUrlRequest: URLRequest(url: WebUri('https://$host/')),
    onLoadStop: (c, url) async {
      if (done.isCompleted) return;
      if (await _isLoggedIn(c, url, host)) {
        await _captureCookies(host, vault);
        done.complete(true);
      }
    },
  );
  await headless.run();
  final ok = await done.future
      .timeout(const Duration(seconds: 10), onTimeout: () => false);
  await headless.dispose();
  return ok;
}

class _LoginWebViewPage extends StatefulWidget {
  const _LoginWebViewPage({required this.host, required this.vault});
  final String host;
  final CookieVault vault;

  @override
  State<_LoginWebViewPage> createState() => _LoginWebViewPageState();
}

class _LoginWebViewPageState extends State<_LoginWebViewPage> {
  bool _done = false;
  double _progress = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Přihlášení přes Plus4U'),
        bottom: _progress < 1
            ? PreferredSize(
                preferredSize: const Size.fromHeight(2),
                child: LinearProgressIndicator(value: _progress, minHeight: 2))
            : null,
      ),
      body: InAppWebView(
        initialUrlRequest: URLRequest(url: WebUri('https://${widget.host}/')),
        onProgressChanged: (_, p) => setState(() => _progress = p / 100),
        onLoadStop: (c, url) async {
          if (_done) return;
          if (await _isLoggedIn(c, url, widget.host)) {
            _done = true;
            final n = await _captureCookies(widget.host, widget.vault);
            debugPrint('Přihlášení: převzato $n cookies');
            if (!context.mounted) return;
            Navigator.of(context).pop(n > 0);
          }
        },
      ),
    );
  }
}
