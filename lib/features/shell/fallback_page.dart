import 'dart:collection';
import 'dart:io';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../core/webview_guard.dart';
import '../../dev/dev_dump.dart';
import '../login/login_webview.dart';
import 'native_routes.dart';

/// Skryje levé menu, horní a spodní lištu webu – navigaci dělá aplikace.
const _hideChromeCss = '''
#main-menu,#main-menu-background,#header,#footer,#loading,#loading-notification-overlay{display:none!important}
#right-container{margin-left:0!important;padding-left:0!important;left:0!important;width:100%!important}
''';

/// Tmavý režim pro stránky, které ho nemají: invertuje barvy a obrázky vrací.
const _darkCss = '''
html{filter:invert(1) hue-rotate(180deg);background:#fff}
img,video,svg,picture,.eval_arc,[style*="background-image"]{filter:invert(1) hue-rotate(180deg)}
''';

String _styleScript(String css) => '''
(function(){var s=document.getElementById('edoo-klient-style');
if(!s){s=document.createElement('style');s.id='edoo-klient-style';
(document.head||document.documentElement).appendChild(s);}
s.textContent=${_jsString(css)};})();''';

String _jsString(String s) =>
    "'${s.replaceAll('\\', '\\\\').replaceAll("'", "\\'").replaceAll('\n', ' ')}'";

/// Pojistka: původní stránka Edookitu bez jeho navigace, pro sekce,
/// které zatím nemají nativní obrazovku.
class FallbackPage extends ConsumerStatefulWidget {
  const FallbackPage(
      {super.key,
      required this.path,
      required this.title,
      this.showAppBar = false});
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
    pushVaultToWebView(host, ref.read(cookieVaultProvider))
        .whenComplete(() => mounted ? setState(() => _ready = true) : null);
  }

  String get _css {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return _hideChromeCss + (dark ? _darkCss : '');
  }

  Future<void> _applyStyle() async {
    try {
      await _c?.evaluateJavascript(source: _styleScript(_css));
    } catch (e) {
      devLog('fallback: styl $e');
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _applyStyle(); // změna motivu za běhu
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
                source: _styleScript(_css),
                injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
              ),
            ]),
            onWebViewCreated: (c) async {
              _c = c;
              if (!Platform.isWindows) return;
              try {
                await pushVaultToController(
                    c, host, ref.read(cookieVaultProvider));
              } catch (e) {
                devLog('fallback: cookies $e');
              }
              await c.loadUrl(
                  urlRequest:
                      URLRequest(url: WebUri('https://$host${widget.path}')));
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
                      c, host, ref.read(cookieVaultProvider));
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
                    widget.title);
                return NavigationActionPolicy.CANCEL;
              }
              return NavigationActionPolicy.ALLOW;
            },
          );
    final body = Stack(children: [
      Positioned.fill(child: web),
      if (_progress < 1)
        Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(value: _progress, minHeight: 2)),
    ]);
    return PopScope(
      canPop: !_canGoBack,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _c?.goBack();
      },
      child: Scaffold(
        appBar: widget.showAppBar
            ? AppBar(title: Text(widget.title), actions: [
                IconButton(
                    tooltip: 'Obnovit',
                    onPressed: () => _c?.reload(),
                    icon: const Icon(Icons.refresh)),
              ])
            : null,
        body: SafeArea(child: body),
      ),
    );
  }
}
