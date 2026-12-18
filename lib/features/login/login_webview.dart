import 'dart:async';
import 'dart:io';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/session/cookie_vault.dart';
import '../../core/session/edoo_client.dart';
import '../../dev/dev_dump.dart';

// Na Windows plugin padá (access violation ve flutter_inappwebview_windows_
// plugin.dll), když se během načítání volá JavaScript/getUrl nebo jeho
// CookieManager. Proto: žádný JavaScript, přihlášení se pozná podle adresy
// z onLoadStop, cookies se čtou přes DevTools protokol a platnost se ověří
// skutečným požadavkem na server.

Future<List<StoredCookie>> _readCookies(
  InAppWebViewController c,
  String host,
) async {
  if (Platform.isWindows) {
    final res = await c.callDevToolsProtocolMethod(
      methodName: 'Network.getCookies',
      parameters: {
        'urls': ['https://$host/'],
      },
    );
    final list = ((res as Map?)?['cookies'] as List?) ?? const [];
    return [
      for (final m in list.cast<Map>())
        StoredCookie(
          name: m['name'] as String,
          value: m['value'] as String,
          domain: (m['domain'] as String?) ?? host,
          path: (m['path'] as String?) ?? '/',
          expires: (m['expires'] is num && (m['expires'] as num) > 0)
              ? DateTime.fromMillisecondsSinceEpoch(
                  ((m['expires'] as num) * 1000).round(),
                )
              : null,
          httpOnly: (m['httpOnly'] as bool?) ?? false,
          secure: (m['secure'] as bool?) ?? false,
        ),
    ];
  }
  final cookies = await CookieManager.instance().getCookies(
    url: WebUri('https://$host/'),
  );
  return [
    for (final k in cookies)
      StoredCookie(
        name: k.name,
        value: '${k.value}',
        domain: k.domain ?? host,
        path: k.path ?? '/',
        expires: k.expiresDate == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(k.expiresDate!),
        httpOnly: k.isHttpOnly ?? false,
        secure: k.isSecure ?? false,
      ),
  ];
}

/// Adresa po dokončeném načtení vypadá jako přihlášená stránka školy.
bool looksLoggedInUrl(Uri? url, String host) =>
    url != null &&
    url.host == host &&
    !url.path.startsWith('/user/login') &&
    !url.path.startsWith('/user/oidc') &&
    !url.path.startsWith('/oidc');

/// Převezme cookies do vaultu a ověří je požadavkem na server.
Future<bool> _captureAndVerify(
  InAppWebViewController c,
  String host,
  CookieVault vault,
) async {
  try {
    devLog('čtu cookies z webview');
    final cookies = await _readCookies(c, host);
    devLog(
      'webview cookies: ${cookies.map((k) => '${k.name}(${k.value.length})@${k.domain}').join(', ')}',
    );
    if (cookies.isEmpty) return false;
    await vault.save(cookies);
    await EdooClient(host: host, vault: vault).getHtml('/');
    devLog('ověření session: OK');
    return true;
  } on SessionExpiredException {
    devLog('ověření session: server chce přihlášení');
    return false;
  } catch (e) {
    devLog('převzetí přihlášení selhalo: $e');
    return false;
  }
}

/// Po načtení stránky ve webview uloží jeho cookies zpět do vaultu
/// (web mohl session obnovit). Jen pokud nějaké cookies jsou.
Future<void> syncCookiesFromController(
  InAppWebViewController c,
  String host,
  CookieVault vault,
) async {
  final cookies = await _readCookies(c, host);
  if (cookies.isNotEmpty) await vault.save(cookies);
}

/// Windows: nahraje cookies z vaultu do běžícího webview přes DevTools
/// (HTTP klient mezitím mohl dostat novou session, webview by měl starou).
Future<void> pushVaultToController(
  InAppWebViewController c,
  String host,
  CookieVault vault,
) async {
  final cookies = await vault.load();
  await c.callDevToolsProtocolMethod(
    methodName: 'Network.setCookies',
    parameters: {
      'cookies': [
        for (final k in cookies)
          {
            'name': k.name,
            'value': k.value,
            'domain': k.domain,
            'path': k.path,
            'secure': k.secure,
            'httpOnly': k.httpOnly,
            if (k.expires != null)
              'expires': k.expires!.millisecondsSinceEpoch / 1000,
          },
      ],
    },
  );
  devLog('webview: nahráno ${cookies.length} cookies přes CDP');
}

/// Před otevřením webview nastaví cookies z vaultu (aby web znal session).
/// Na Windows to dělá [pushVaultToController] až nad vytvořeným webview.
Future<void> pushVaultToWebView(String host, CookieVault vault) async {
  if (Platform.isWindows) return;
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

/// Přihlášení přes Plus4U (včetně 2FA) ve webview. Vrací true po úspěchu.
/// [silent] zkusí neviditelně obnovit session (Plus4U si často pamatuje
/// přihlášení) s časovým limitem 10 s.
Future<bool> showLoginWebView(
  BuildContext context, {
  required String host,
  required CookieVault vault,
  bool silent = false,
}) async {
  if (silent) return _silentLogin(host, vault);
  final ok = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _LoginWebViewPage(host: host, vault: vault),
    ),
  );
  return ok ?? false;
}

Future<bool> _silentLogin(String host, CookieVault vault) async {
  final done = Completer<bool>();
  var busy = false;
  final headless = HeadlessInAppWebView(
    initialUrlRequest: URLRequest(url: WebUri('https://$host/')),
    onPermissionRequest: (_, req) async => PermissionResponse(
      resources: req.resources,
      action: PermissionResponseAction.DENY,
    ),
    onCreateWindow: (_, _) async => false,
    onLoadStop: (c, url) async {
      if (done.isCompleted || busy || !looksLoggedInUrl(url, host)) return;
      busy = true;
      final ok = await _captureAndVerify(c, host, vault);
      busy = false;
      if (ok && !done.isCompleted) done.complete(true);
    },
  );
  await headless.run();
  final ok = await done.future.timeout(
    const Duration(seconds: 10),
    onTimeout: () => false,
  );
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
  bool _busy = false;
  bool _done = false;
  double _progress = 0;
  InAppWebViewController? _c;

  Future<void> _check({bool manual = false}) async {
    final c = _c;
    if (_done || _busy || c == null) return;
    _busy = true;
    final ok = await _captureAndVerify(c, widget.host, widget.vault);
    _busy = false;
    if (!mounted) return;
    if (!ok) {
      if (manual) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Ještě nejsi přihlášený – dokonči přihlášení.'),
          ),
        );
      }
      return;
    }
    _done = true;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Přihlášení přes Plus4U'),
        actions: [
          TextButton(
            onPressed: () => _check(manual: true),
            child: const Text('Hotovo'),
          ),
        ],
        bottom: _progress < 1
            ? PreferredSize(
                preferredSize: const Size.fromHeight(2),
                child: LinearProgressIndicator(value: _progress, minHeight: 2),
              )
            : null,
      ),
      body: InAppWebView(
        initialUrlRequest: URLRequest(url: WebUri('https://${widget.host}/')),
        onWebViewCreated: (c) => _c = c,
        // Nástěnka Edookitu žádá o oprávnění k oznámením (Firebase);
        // bez obsluhy plugin na Windows padá. Oprávnění vždy zamítnout.
        onPermissionRequest: (_, req) async {
          devLog('žádost o oprávnění: ${req.resources}');
          return PermissionResponse(
            resources: req.resources,
            action: PermissionResponseAction.DENY,
          );
        },
        onCreateWindow: (_, _) async => false,
        onProgressChanged: (_, p) {
          if (mounted) setState(() => _progress = p / 100);
        },
        onLoadStop: (_, url) {
          devLog('načteno: ${url?.host}${url?.path}');
          if (looksLoggedInUrl(url, widget.host)) _check();
        },
      ),
    );
  }
}
