import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/native_files.dart';
import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../core/webview_guard.dart';
import '../../ui/status_message.dart';
import '../../dev/dev_dump.dart';
import '../detail/open_file.dart';
import '../login/login_webview.dart';
import 'menu_provider.dart';
import 'native_routes.dart';
import 'page_url.dart';
import 'tab_reselect.dart';

/// Skryje levé menu, horní a spodní lištu webu – navigaci dělá aplikace.
const _hideChromeCss = '''
#main-menu,#main-menu-background,#header,#footer,#loading,#loading-notification-overlay{display:none!important}
#right-container{margin-left:0!important;padding-left:0!important;left:0!important;width:100%!important}
''';

/// Tmavý režim pro stránky, které ho nemají: celá stránka se invertuje
/// a barevné věci se invertují zpátky (= původní barvy). Zpětně se
/// invertuje jen nejvyšší takový prvek – vnořený by se převrátil dvakrát.
/// Média se řeší CSS hned (před doběhnutím skriptu), ostatní skript níže.
const _darkCss = '''
html{filter:invert(1) hue-rotate(180deg);background:#fff}
img,video,svg,canvas,picture,iframe,.eval_arc,.edoo-keep{filter:invert(1) hue-rotate(180deg)!important}
.edoo-keep img,.edoo-keep video,.edoo-keep svg,.edoo-keep canvas,.edoo-keep picture,.edoo-keep iframe,.edoo-keep .eval_arc,.edoo-keep .edoo-keep,
svg svg,picture img,.eval_arc img,.eval_arc svg,.eval_arc canvas{filter:none!important}
.edoo-badge{filter:invert(1) hue-rotate(180deg) brightness(.78)!important}
.eval_arc .arc{color:#e6e8eb!important}
.eval_arc polygon,.eval_arc circle{fill:#e6e8eb!important;stroke:#e6e8eb!important}
.edoo-badge,.edoo-badge *{color:#000!important}
.edoo-badge img,.edoo-badge svg,.edoo-badge .edoo-keep,.edoo-badge .edoo-badge{filter:none!important}
''';

/// Označí `.edoo-keep` prvky, které mají zůstat v původních barvách:
/// sytá barva pozadí (štítky písemek, barevné známky…) nebo obrázek
/// na pozadí (odznaky, ikony). Běží po načtení a po změnách (AJAX).
const _keepColorsJs = r'''
(function(){
if(!window.__edooDark){document.querySelectorAll('.edoo-keep,.edoo-badge').forEach(function(e){e.classList.remove('edoo-keep','edoo-badge')});return;}
function rgb(c){var m=/rgba?\(([^)]+)\)/.exec(c||'');if(!m)return null;var p=m[1].split(',').map(parseFloat);
if(p.length>3&&p[3]<0.3)return null;return p;}
function sat(p){if(!p)return 0;var mx=Math.max(p[0],p[1],p[2]),mn=Math.min(p[0],p[1],p[2]);return (mx-mn)/255;}
function light(p){return p&&(0.299*p[0]+0.587*p[1]+0.114*p[2])>200;}
var media='img,video,svg,canvas,picture,iframe,.eval_arc';
document.querySelectorAll('body *').forEach(function(e){
 if(e.classList.contains('edoo-keep')||e.classList.contains('edoo-badge'))return;
 if(e.matches(media)||e.closest(media)||e.parentElement&&e.parentElement.closest('.edoo-keep,.edoo-badge'))return;
 var cs=getComputedStyle(e),bg=rgb(cs.backgroundColor);
 // Barevný štítek s textem: tlumená barva a černý text (čitelné v tmavém).
 if(sat(bg)>0.25){e.classList.add((e.textContent||'').trim()?'edoo-badge':'edoo-keep');return;}
 // Obrázek na pozadí (odznak, ikona) – ale ne na světlém podkladu
 // (kulaté tlačítko apod.): ten má zůstat tmavý jako zbytek stránky.
 if((cs.backgroundImage||'').indexOf('url(')>=0&&!light(bg))e.classList.add('edoo-keep');
});
if(!window.__edooObs){var t;window.__edooObs=new MutationObserver(function(){clearTimeout(t);t=setTimeout(window.__edooKeep,300)});
window.__edooObs.observe(document.body,{childList:true,subtree:true});}
})();
''';

/// Na začátku dokumentu (AT_DOCUMENT_START) ještě nemusí existovat ani
/// `<html>` – styl se pak vloží, jakmile ho parser vytvoří. Jinak by se
/// stránka do onLoadStop vykreslila původně bíle (oslňující probliknutí).
String _styleScript(String css, {required bool dark}) =>
    '''
(function(){window.__edooDark=$dark;
function put(){var s=document.getElementById('edoo-klient-style');
if(!s){s=document.createElement('style');s.id='edoo-klient-style';
(document.head||document.documentElement).appendChild(s);}
s.textContent=${_jsString(css)};}
if(document.documentElement)put();else{var o=new MutationObserver(function(){if(document.documentElement){o.disconnect();put();}});
o.observe(document,{childList:true,subtree:true});}
window.__edooKeep=function(){$_keepColorsJs};
if(document.body)window.__edooKeep();else document.addEventListener('DOMContentLoaded',function(){window.__edooKeep();});})();''';

String _jsString(String s) =>
    "'${s.replaceAll('\\', '\\\\').replaceAll("'", "\\'").replaceAll('\n', ' ')}'";

enum _Cover { none, restoring, login, failed, actionFailed }

/// Pojistka: původní stránka Edookitu bez jeho navigace, pro sekce,
/// které zatím nemají nativní obrazovku.
class FallbackPage extends ConsumerStatefulWidget {
  const FallbackPage({
    super.key,
    required this.path,
    required this.title,
    this.showAppBar = false,
  });
  final String path;
  final String title;
  final bool showAppBar;

  @override
  ConsumerState<FallbackPage> createState() => _FallbackPageState();
}

class _FallbackPageState extends ConsumerState<FallbackPage> {
  InAppWebViewController? _c;
  double _progress = 0;
  bool _canGoBack = false;
  bool _ready = false;

  /// Co zakrývá web: nic / obnovuje se / nejde načíst.
  _Cover _cover = _Cover.none;
  bool _loadFailed = false;
  bool _autoRetried = false;
  bool _forgetHistory = false;
  Timer? _restoreLimit;

  /// Kam se vrátit po obnovení přihlášení nebo připojení.
  WebUri? _returnTo;

  @override
  void initState() {
    super.initState();
    final host = ref.read(settingsProvider).schoolHost;
    pushVaultToWebView(
      host,
      ref.read(cookieVaultProvider),
    ).whenComplete(() => mounted ? setState(() => _ready = true) : null);
  }

  bool get _dark => Theme.of(context).brightness == Brightness.dark;

  String get _script =>
      _styleScript(_hideChromeCss + (_dark ? _darkCss : ''), dark: _dark);

  Future<void> _applyStyle() async {
    try {
      await _c?.evaluateJavascript(source: _script);
    } catch (e) {
      devLog('fallback: styl $e');
    }
  }

  ValueListenable<int>? _reselect;

  /// Výchozí adresa pro návrat; bez akce (`do=`), ta se neopakuje.
  WebUri get _start {
    final u = Uri.parse(widget.path);
    return WebUri(
      'https://${ref.read(settingsProvider).schoolHost}'
      '${hasAction(u) ? u.path : widget.path}',
    );
  }

  /// Znovu načte stránku, na které to skončilo (nebo výchozí).
  Future<void> _restore() async {
    final c = _c;
    if (c == null || !mounted) return;
    // Přihlašovací stránka nesmí zůstat v historii pro tlačítko Zpět.
    if (_cover == _Cover.login) _forgetHistory = true;
    _showRestoring();
    if (Platform.isWindows) {
      try {
        await pushVaultToController(
          c,
          ref.read(settingsProvider).schoolHost,
          ref.read(cookieVaultProvider),
        );
      } catch (e) {
        devLog('fallback: cookies $e');
      }
    }
    await c.loadUrl(urlRequest: URLRequest(url: _returnTo ?? _start));
  }

  /// Zakrytí s pojistkou: kdyby stránka nikdy nedoběhla, nabídne se ručně.
  void _showRestoring() {
    setState(() => _cover = _Cover.restoring);
    _restoreLimit?.cancel();
    _restoreLimit = Timer(const Duration(seconds: 25), () {
      if (mounted && _cover == _Cover.restoring) {
        setState(() => _cover = _Cover.failed);
      }
    });
  }

  /// Po nepovedené akci zpět na stránku, kde byla spuštěná (prohlížeč si
  /// často pamatuje i vyplněný formulář). Akce sama se neopakuje.
  Future<void> _backFromAction() async {
    final c = _c;
    if (c != null && await c.canGoBack()) {
      if (!mounted) return;
      _showRestoring();
      await c.goBack();
    } else {
      await _restore();
    }
  }

  /// Obnovení tlačítkem; adresa, která něco provádí, se nenačítá znovu.
  Future<void> _refresh() async {
    final url = await _c?.getUrl();
    final host = ref.read(settingsProvider).schoolHost;
    if (isRepeatable(url, host: host)) {
      await _c?.reload();
    } else {
      await _restore();
    }
  }

  /// Chyba 5xx bývá i vypršelé přihlášení. To pozná stažení hlavní stránky;
  /// po obnovení se tahle stránka načte znovu.
  void _onServerError(WebResourceRequest req, WebResourceResponse res) {
    if (!mounted ||
        !(req.isForMainFrame ?? false) ||
        (res.statusCode ?? 0) < 500) {
      return;
    }
    devLog('fallback: server ${res.statusCode}');
    _loadFailed = true;
    _restoreLimit?.cancel();
    final host = ref.read(settingsProvider).schoolHost;
    if (isRepeatable(req.url, method: req.method, host: host)) {
      _returnTo = req.url;
      setState(() => _cover = _Cover.failed);
    } else {
      setState(() => _cover = _Cover.actionFailed);
    }
    unawaited(ref.read(menuResourceProvider).refresh(force: true));
  }

  void _onLoadError(WebResourceRequest req, WebResourceError err) {
    if (!isPageLoadError(req, err) || !mounted) return;
    devLog('fallback: chyba ${err.type} ${err.description}');
    final scheme = req.url.scheme;
    if (scheme != 'https' && scheme != 'http') return;
    _loadFailed = true;
    final host = ref.read(settingsProvider).schoolHost;
    if (isRepeatable(req.url, method: req.method, host: host)) {
      _returnTo = req.url;
    } else if (req.url.host == host) {
      // Formulář nebo odkaz, který něco provádí: nevíme, jestli to server
      // stihl. Nikdy neopakovat sami.
      _restoreLimit?.cancel();
      setState(() => _cover = _Cover.actionFailed);
      return;
    }
    // První chyba po probuzení bývá jen mrtvé spojení → jednou zkusit samo.
    final retry = !_autoRetried;
    _autoRetried = true;
    if (retry) {
      _showRestoring();
      Future.delayed(const Duration(milliseconds: 1500), _restore);
    } else {
      _restoreLimit?.cancel();
      setState(() => _cover = _Cover.failed);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _applyStyle(); // změna motivu za běhu
    final r = TabReselect.of(context);
    if (r != _reselect) {
      _reselect?.removeListener(_onReselect);
      _reselect = r?..addListener(_onReselect);
    }
  }

  @override
  void dispose() {
    _reselect?.removeListener(_onReselect);
    _restoreLimit?.cancel();
    super.dispose();
  }

  /// Znovu klepnutá záložka: jinde než na výchozí adrese → zpět na ni,
  /// jinak plynule nahoru.
  Future<void> _onReselect() async {
    final c = _c;
    if (c == null) return;
    final url = await c.getUrl();
    final start = Uri.parse(widget.path);
    final here = url == null
        ? null
        : url.path + (url.hasQuery ? '?${url.query}' : '');
    final startStr = start.path + (start.hasQuery ? '?${start.query}' : '');
    if (here != startStr) {
      final host = ref.read(settingsProvider).schoolHost;
      await c.loadUrl(
        urlRequest: URLRequest(url: WebUri('https://$host${widget.path}')),
      );
    } else {
      // Odscrollováno → plynule nahoru; už nahoře → obnovit (zavře i
      // otevřená okna stránky, např. „Informace o hodině“).
      final y = await c.evaluateJavascript(source: 'window.scrollY');
      if (y is num && y > 4) {
        await c.evaluateJavascript(
          source: "window.scrollTo({top:0,behavior:'smooth'})",
        );
      } else {
        await c.reload();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final host = ref.watch(settingsProvider.select((s) => s.schoolHost));
    final bg = Theme.of(context).colorScheme.surface;
    ref.listen(pageRefreshProvider, (_, _) {
      final expired = ref.read(sessionExpiredProvider);
      if (_cover == _Cover.failed || (_cover == _Cover.login && !expired)) {
        _restore();
      }
    });
    final web = !_ready
        ? ColoredBox(color: bg)
        : InAppWebView(
            initialUrlRequest: Platform.isWindows
                ? null
                : URLRequest(url: WebUri('https://$host${widget.path}')),
            initialSettings: InAppWebViewSettings(
              useShouldOverrideUrlLoading: true,
              transparentBackground: true,
              // Bez toho Android WebView klepnutí na přílohu tiše zahodí.
              useOnDownloadStart: Platform.isAndroid,
            ),
            initialUserScripts: UnmodifiableListView([
              UserScript(
                source: _script,
                injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
              ),
            ]),
            onWebViewCreated: (c) async {
              _c = c;
              if (!Platform.isWindows) return;
              try {
                await pushVaultToController(
                  c,
                  host,
                  ref.read(cookieVaultProvider),
                );
              } catch (e) {
                devLog('fallback: cookies $e');
              }
              await c.loadUrl(
                urlRequest: URLRequest(
                  url: WebUri('https://$host${widget.path}'),
                ),
              );
            },
            onDownloadStartRequest: (_, r) => openAttachment(
              context,
              ref,
              r.url,
              name: r.suggestedFilename,
              mime: r.mimeType,
            ),
            onLoadStart: (_, _) => _loadFailed = false,
            onReceivedError: (_, req, err) => _onLoadError(req, err),
            onReceivedHttpError: (_, req, res) => _onServerError(req, res),
            onPermissionRequest: denyPermissions,
            onCreateWindow: blockNewWindows,
            onProgressChanged: (_, p) {
              if (mounted) setState(() => _progress = p / 100);
            },
            onLoadStop: (c, url) async {
              _applyStyle();
              devLog('fallback: načteno ${url?.host}${url?.path}');
              if (!mounted || _loadFailed || url == null) return;
              if (url.host != host) {
                setState(() => _cover = _Cover.none);
                return;
              }
              if (_cover == _Cover.login &&
                  url.path == '/' &&
                  _start.path != '/') {
                // Web se přihlásil sám a skončil na hlavním panelu. Původní
                // stránka se vrátí, až se obnoví i přihlášení aplikace.
                if (!ref.read(sessionExpiredProvider)) await _restore();
                return;
              }
              if (looksLoggedInUrl(url, host)) {
                if (isRepeatable(url, host: host)) _returnTo = url;
                _autoRetried = false;
                _restoreLimit?.cancel();
                setState(() => _cover = _Cover.none);
                if (_forgetHistory) {
                  _forgetHistory = false;
                  try {
                    await c.clearHistory();
                    if (mounted) setState(() => _canGoBack = false);
                  } catch (e) {
                    devLog('fallback: historie $e'); // Windows to neumí
                  }
                }
                if (!mounted) return;
                try {
                  await syncCookiesFromController(
                    c,
                    host,
                    ref.read(cookieVaultProvider),
                    stillLoggedIn: () =>
                        mounted && ref.read(authProvider) == AuthState.loggedIn,
                  );
                } catch (e) {
                  devLog('fallback: sync cookies $e');
                }
              } else if (url.path.startsWith('/user/login')) {
                devLog('fallback: web chce přihlášení');
                setState(() => _cover = _Cover.login);
                ref.read(sessionExpiredProvider.notifier).set(true);
              }
            },
            onUpdateVisitedHistory: (c, _, _) async {
              final b = await c.canGoBack();
              if (mounted && b != _canGoBack) setState(() => _canGoBack = b);
            },
            shouldOverrideUrlLoading: (_, action) async {
              final url = action.request.url;
              if (url != null &&
                  (url.scheme == 'mailto' || url.scheme == 'tel')) {
                unawaited(openLink(url));
                return NavigationActionPolicy.CANCEL;
              }
              if (url != null &&
                  url.host == host &&
                  action.isForMainFrame &&
                  _cover == _Cover.none && // ne přesměrování při přihlášení
                  nativeRouteFor(url.path) != null &&
                  url.path != Uri.parse(widget.path).path) {
                openEdooPath(
                  context,
                  url.path + (url.hasQuery ? '?${url.query}' : ''),
                  widget.title,
                );
                return NavigationActionPolicy.CANCEL;
              }
              return NavigationActionPolicy.ALLOW;
            },
          );
    final body = Stack(
      children: [
        Positioned.fill(child: web),
        if (_cover != _Cover.none)
          Positioned.fill(
            child: ColoredBox(
              color: bg,
              child: switch (_cover) {
                _Cover.failed => StatusMessage(
                  icon: Icons.cloud_off,
                  text: 'Nelze se připojit',
                  onRetry: _restore,
                ),
                _Cover.actionFailed => StatusMessage(
                  icon: Icons.warning_amber_rounded,
                  text:
                      'Spojení vypadlo během odesílání. Zkontroluj, jestli se '
                      'to provedlo, než to zkusíš znovu.',
                  retryLabel: 'Zpět na stránku',
                  onRetry: _backFromAction,
                ),
                _Cover.login => const StatusMessage(
                  icon: Icons.lock_clock_outlined,
                  text: 'Obnovuji přihlášení…',
                ),
                _ => null,
              },
            ),
          ),
        if (_progress < 1)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(value: _progress, minHeight: 2),
          ),
      ],
    );
    return PopScope(
      canPop: !_canGoBack,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _c?.goBack();
      },
      child: Scaffold(
        appBar: widget.showAppBar
            ? AppBar(
                title: Text(widget.title),
                actions: [
                  IconButton(
                    tooltip: 'Obnovit',
                    onPressed: _refresh,
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              )
            : null,
        body: SafeArea(child: body),
      ),
    );
  }
}
