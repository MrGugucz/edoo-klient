import 'dart:collection';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../core/webview_guard.dart';
import '../../dev/dev_dump.dart';
import '../login/login_webview.dart';
import 'native_routes.dart';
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
    final web = !_ready
        ? ColoredBox(color: bg)
        : InAppWebView(
            initialUrlRequest: Platform.isWindows
                ? null
                : URLRequest(url: WebUri('https://$host${widget.path}')),
            initialSettings: InAppWebViewSettings(
              useShouldOverrideUrlLoading: true,
              transparentBackground: true,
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
            onPermissionRequest: denyPermissions,
            onCreateWindow: blockNewWindows,
            onProgressChanged: (_, p) {
              if (mounted) setState(() => _progress = p / 100);
            },
            onLoadStop: (c, url) async {
              _applyStyle();
              devLog('fallback: načteno ${url?.host}${url?.path}');
              if (url == null || url.host != host) return;
              if (looksLoggedInUrl(url, host)) {
                try {
                  await syncCookiesFromController(
                    c,
                    host,
                    ref.read(cookieVaultProvider),
                  );
                } catch (e) {
                  devLog('fallback: sync cookies $e');
                }
              } else if (url.path.startsWith('/user/login')) {
                devLog('fallback: web chce přihlášení');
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
                  url.host == host &&
                  action.isForMainFrame &&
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
                    onPressed: () => _c?.reload(),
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
