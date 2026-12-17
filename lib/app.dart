import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/providers.dart';
import 'core/session/keep_alive.dart';
import 'core/settings.dart';
import 'core/theme.dart';
import 'dev/dev_dump.dart';
import 'features/login/login_screen.dart';
import 'features/login/login_webview.dart';

final navigatorKey = GlobalKey<NavigatorState>();

class EdooApp extends ConsumerStatefulWidget {
  const EdooApp({super.key});

  @override
  ConsumerState<EdooApp> createState() => _EdooAppState();
}

class _EdooAppState extends ConsumerState<EdooApp> with WidgetsBindingObserver {
  SessionKeepAlive? _keepAlive;
  bool _relogging = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _keepAlive?.stop();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) {
      _keepAlive?.start();
    } else if (s == AppLifecycleState.paused) {
      _keepAlive?.stop();
    }
  }

  void _onLoggedIn() {
    devLog('app: přihlášen, spouštím keep-alive');
    final client = ref.read(edooClientProvider);
    _keepAlive?.stop();
    _keepAlive = SessionKeepAlive(client.extendSession)..start();
    devDumpIfRequested(client);
  }

  Future<void> _relogin() async {
    if (_relogging) return;
    _relogging = true;
    final host = ref.read(settingsProvider).schoolHost;
    final vault = ref.read(cookieVaultProvider);
    final ctx = navigatorKey.currentContext;
    var ok = false;
    if (ctx != null) {
      await pushVaultToWebView(host, vault);
      if (!ctx.mounted) return;
      ok = await showLoginWebView(ctx, host: host, vault: vault, silent: true);
      final ctx2 = navigatorKey.currentContext;
      if (!ok && ctx2 != null && ctx2.mounted) {
        ok = await showLoginWebView(ctx2, host: host, vault: vault);
      }
    }
    _relogging = false;
    if (ok) {
      ref.read(sessionExpiredProvider.notifier).set(false);
      ref.read(fetchQueueProvider).resume();
    } else {
      ref.read(authProvider.notifier).set(AuthState.loggedOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mode = ref.watch(settingsProvider.select((s) => s.themeMode));
    final auth = ref.watch(authProvider);
    ref.listen(authProvider, (prev, next) {
      if (next == AuthState.loggedIn) _onLoggedIn();
      if (next == AuthState.loggedOut) _keepAlive?.stop();
    });
    ref.listen(sessionExpiredProvider, (prev, next) {
      if (next) _relogin();
    });
    return MaterialApp(
      title: 'Edoo Klient',
      navigatorKey: navigatorKey,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: switch (mode) {
        AppThemeMode.system => ThemeMode.system,
        AppThemeMode.light => ThemeMode.light,
        AppThemeMode.dark => ThemeMode.dark,
      },
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        child: switch (auth) {
          AuthState.unknown => const Scaffold(key: ValueKey('splash')),
          AuthState.loggedOut => const LoginScreen(key: ValueKey('login')),
          AuthState.loggedIn => const Scaffold(
              key: ValueKey('shell'),
              body: Center(child: Text('Přihlášeno')),
            ),
        },
      ),
    );
  }
}
