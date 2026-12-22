import 'dart:async';
import 'dart:io';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/session/cookie_vault.dart';
import '../../core/session/edoo_client.dart';
import '../../core/session/session_recovery.dart';
import '../../core/webview_guard.dart';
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

/// Převezme cookies do vaultu a ověří je požadavkem na server. null = server
/// neodpověděl pořádně, takže o přihlášení nic nevíme.
Future<bool?> _captureAndVerify(
  InAppWebViewController c,
  String host,
  CookieVault vault, {
  bool Function()? cancelled,
}) async {
  try {
    devLog('čtu cookies z webview');
    final cookies = await _readCookies(c, host);
    devLog(
      'webview cookies: ${cookies.map((k) => '${k.name}(${k.value.length})@${k.domain}').join(', ')}',
    );
    if (cookies.isEmpty || (cancelled?.call() ?? false)) return false;
    await vault.save(cookies);
    await EdooClient(host: host, vault: vault).getHtml('/');
    devLog('ověření session: OK');
    return true;
  } on SessionExpiredException catch (e) {
    devLog('ověření session: server chce přihlášení (500: ${e.serverError})');
    // Chyba 500 hned po přihlášení = má potíže server, ne přihlášení.
    return e.serverError ? null : false;
  } catch (e) {
    devLog('převzetí přihlášení selhalo: $e');
    return null;
  }
}

/// Po načtení stránky ve webview uloží jeho cookies zpět do vaultu
/// (web mohl session obnovit). Jen pokud nějaké cookies jsou.
Future<void> syncCookiesFromController(
  InAppWebViewController c,
  String host,
  CookieVault vault, {
  required bool Function() stillLoggedIn,
}) async {
  final cookies = await _readCookies(c, host);
  if (cookies.isNotEmpty && stillLoggedIn()) await vault.save(cookies);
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

/// Zapomene ve webview starou session školy (přihlášení u Plus4U zůstane).
/// S vypršelou session by i přihlašovací stránka vracela jen chybu 500.
Future<void> _forgetSchool(InAppWebViewController? c, String host) async {
  final url = 'https://$host/';
  try {
    if (!Platform.isWindows) {
      await CookieManager.instance().deleteCookies(url: WebUri(url));
      return;
    }
    final res = await c!.callDevToolsProtocolMethod(
      methodName: 'Network.getCookies',
      parameters: {
        'urls': [url],
      },
    );
    for (final k in (((res as Map?)?['cookies'] as List?) ?? const [])) {
      await c.callDevToolsProtocolMethod(
        methodName: 'Network.deleteCookies',
        parameters: {
          'name': (k as Map)['name'],
          'domain': k['domain'],
          'path': k['path'],
        },
      );
    }
  } catch (e) {
    devLog('login: mazání staré session $e');
  }
}

/// Windows umí cookies měnit až nad vytvořeným webview, proto se tam stránka
/// otevře ručně až potom.
Future<void> _openLogin(InAppWebViewController c, String host) async {
  if (!Platform.isWindows) return;
  await _forgetSchool(c, host);
  await c.loadUrl(urlRequest: URLRequest(url: WebUri('https://$host/')));
}

URLRequest? _loginRequest(String host) =>
    Platform.isWindows ? null : URLRequest(url: WebUri('https://$host/'));

/// Klepne na „Přihlásit přes Plus4U“ na přihlašovací stránce školy.
/// Sama stránka se nepřihlásí, ani když si Plus4U uživatele pamatuje.
class LoginButtonClicker {
  int _tries = 0;

  /// Vrací false, když už další klepnutí nemá smysl.
  Future<bool> click(InAppWebViewController c) async {
    if (_tries >= 2) return false;
    // Podruhé: web si myslí, že je přihlášený, ale server ne → nejdřív
    // zapomenout uložené přihlášení webu, jinak by se točil dokola.
    final forget = _tries++ > 0;
    devLog('login: klepám na Plus4U (pokus $_tries)');
    await c.evaluateJavascript(
      source:
          """(async function(){
try{if($forget&&typeof clientLogout==='function')await clientLogout();}catch(e){}
if(typeof idmLoginClick==='function')idmLoginClick();
else{var b=document.querySelector('.plus4ULoginButton');if(b)b.click();}
})();""",
    );
    return true;
  }
}

bool _isSchoolLogin(Uri? url, String host) =>
    url != null && url.host == host && url.path.startsWith('/user/login');

/// Přihlášení přes Plus4U (včetně 2FA) ve webview. Vrací true po úspěchu.
Future<bool> showLoginWebView(
  BuildContext context, {
  required String host,
  required CookieVault vault,
}) async {
  if (!Platform.isWindows) await _forgetSchool(null, host);
  if (!context.mounted) return false;
  final ok = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _LoginWebViewPage(host: host, vault: vault),
    ),
  );
  return ok ?? false;
}

/// Neviditelně obnoví přihlášení. Plus4U si ho obvykle pamatuje, pak to
/// trvá pár sekund a uživatel nic nezadává.
/// [cancelled] = uživatel se mezitím odhlásil, session se nesmí uložit.
Future<SilentLogin> silentLogin(
  String host,
  CookieVault vault, {
  required bool Function() cancelled,
}) async {
  final done = Completer<SilentLogin>();
  void finish(SilentLogin r) {
    if (!done.isCompleted) done.complete(r);
  }

  final clicker = LoginButtonClicker();
  var busy = false;
  var failed = false;
  var anyPage = false;
  Timer? waitForReturn;
  if (!Platform.isWindows) await _forgetSchool(null, host);
  final headless = HeadlessInAppWebView(
    initialUrlRequest: _loginRequest(host),
    onWebViewCreated: (c) => _openLogin(c, host),
    onPermissionRequest: denyPermissions,
    onCreateWindow: blockNewWindows,
    onLoadStart: (_, _) => failed = false,
    onReceivedError: (_, req, err) {
      if (!isPageLoadError(req, err)) return;
      devLog('relogin: chyba stránky ${err.description}');
      failed = true;
      finish(SilentLogin.unreachable);
    },
    onLoadStop: (c, url) async {
      if (done.isCompleted || failed || busy) return;
      devLog('relogin: načteno ${url?.host}${url?.path}');
      anyPage = true;
      waitForReturn?.cancel();
      if (looksLoggedInUrl(url, host)) {
        busy = true;
        final ok = await _captureAndVerify(
          c,
          host,
          vault,
          cancelled: cancelled,
        );
        busy = false;
        if (ok ?? false) finish(SilentLogin.ok);
        if (ok == null) finish(SilentLogin.unreachable);
      } else if (_isSchoolLogin(url, host)) {
        if (!await clicker.click(c)) finish(SilentLogin.needsUser);
      } else if (url?.host != host) {
        // Plus4U: buď hned přesměruje zpět, nebo čeká na heslo/2FA.
        waitForReturn = Timer(
          const Duration(seconds: 8),
          () => finish(SilentLogin.needsUser),
        );
      }
    },
  );
  try {
    await headless.run();
    return await done.future.timeout(
      const Duration(seconds: 30),
      onTimeout: () =>
          anyPage ? SilentLogin.needsUser : SilentLogin.unreachable,
    );
  } finally {
    waitForReturn?.cancel();
    await headless.dispose();
  }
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
  final _clicker = LoginButtonClicker();

  Future<void> _check({bool manual = false}) async {
    final c = _c;
    if (_done || _busy || c == null) return;
    _busy = true;
    final ok = await _captureAndVerify(c, widget.host, widget.vault);
    _busy = false;
    if (!mounted) return;
    if (ok != true) {
      if (manual) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ok == null
                  ? 'Server teď neodpovídá, zkus to za chvíli.'
                  : 'Ještě nejsi přihlášený – dokonči přihlášení.',
            ),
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
        initialUrlRequest: _loginRequest(widget.host),
        onWebViewCreated: (c) {
          _c = c;
          _openLogin(c, widget.host);
        },
        // Nástěnka Edookitu žádá o oprávnění k oznámením (Firebase);
        // bez obsluhy plugin na Windows padá. Oprávnění vždy zamítnout.
        onPermissionRequest: denyPermissions,
        onCreateWindow: blockNewWindows,
        onProgressChanged: (_, p) {
          if (mounted) setState(() => _progress = p / 100);
        },
        onLoadStop: (c, url) {
          devLog('načteno: ${url?.host}${url?.path}');
          if (looksLoggedInUrl(url, widget.host)) {
            _check();
          } else if (_isSchoolLogin(url, widget.host)) {
            _clicker.click(c);
          }
        },
      ),
    );
  }
}
