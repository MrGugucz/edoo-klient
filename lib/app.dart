import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/providers.dart';
import 'core/session/keep_alive.dart';
import 'core/session/session_recovery.dart';
import 'core/settings.dart';
import 'core/theme.dart';
import 'dev/dev_dump.dart';
import 'features/dashboard/dashboard_providers.dart';
import 'features/login/login_screen.dart';
import 'features/login/login_webview.dart';
import 'features/preload.dart';
import 'features/shell/app_shell.dart';
import 'features/update/update_controller.dart';
import 'ui/fade_in.dart';

final navigatorKey = GlobalKey<NavigatorState>();

class EdooApp extends ConsumerStatefulWidget {
  const EdooApp({super.key});

  @override
  ConsumerState<EdooApp> createState() => _EdooAppState();
}

class _EdooAppState extends ConsumerState<EdooApp> with WidgetsBindingObserver {
  SessionKeepAlive? _keepAlive;
  DateTime? _awaySince;
  StreamSubscription<List<ConnectivityResult>>? _net;
  Timer? _minute;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => ref.read(updateProvider.notifier).checkIfDue(),
    );
    // Půlnoc u otevřené aplikace.
    _minute = Timer.periodic(
      const Duration(minutes: 1),
      (_) => ref.read(todayProvider.notifier).refresh(),
    );
    // Připojení se vrátilo → dotáhnout, co chybí nebo zestárlo.
    _net = Connectivity().onConnectivityChanged.listen((r) {
      if (r.any((x) => x != ConnectivityResult.none)) _wakeUp();
    }, onError: (Object e) => devLog('síť: $e'));
  }

  void _preload() {
    if (ref.read(authProvider) != AuthState.loggedIn) return;
    unawaited(ref.read(preloaderProvider).run());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _net?.cancel();
    _minute?.cancel();
    _recovery.stop();
    _keepAlive?.stop();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) {
      if (ref.read(authProvider) == AuthState.loggedIn) _keepAlive?.start();
      final away = _awaySince;
      _awaySince = null;
      _wakeUp(
        checkSession:
            away != null &&
            DateTime.now().difference(away) > const Duration(minutes: 5),
      );
      return;
    }
    _awaySince ??= DateTime.now();
    if (s == AppLifecycleState.paused) {
      _keepAlive?.stop();
      _recovery.stop();
      ref.read(preloaderProvider).cancel();
    }
  }

  void _onLoggedIn() {
    devLog('app: přihlášen, spouštím keep-alive');
    final client = ref.read(edooClientProvider);
    _keepAlive?.stop();
    _keepAlive = SessionKeepAlive(client.extendSession)..start();
    // Dump (jen vývoj) posouvá stejný filtr týdne na serveru → až po něm.
    devDumpIfRequested(client).whenComplete(_preload);
  }

  /// Vypršelé přihlášení: potichu obnovit, jinak ukázat přihlášení.
  late final _recovery = SessionRecovery(
    silent: () => silentLogin(
      ref.read(settingsProvider).schoolHost,
      ref.read(cookieVaultProvider),
      cancelled: () => ref.read(authProvider) != AuthState.loggedIn,
    ),
    interactive: () async {
      final ctx = navigatorKey.currentContext;
      if (ctx == null || !ctx.mounted) return false;
      final ok = await showLoginWebView(
        ctx,
        host: ref.read(settingsProvider).schoolHost,
        vault: ref.read(cookieVaultProvider),
      );
      // Mohl se přihlásit někdo jiný → data předchozího účtu pryč.
      if (ok) await ref.read(localDataProvider).clear();
      return ok;
    },
    onRecovered: () {
      ref.read(sessionExpiredProvider.notifier).set(false);
      ref.read(fetchQueueProvider).resume();
      ref.read(preloaderProvider).cancel();
      _preload();
      ref.read(pageRefreshProvider.notifier).bump();
    },
    onGivenUp: () => ref.read(authProvider.notifier).set(AuthState.loggedOut),
  );

  /// Aplikace je zase vidět nebo se vrátila síť.
  void _wakeUp({bool checkSession = false}) {
    unawaited(ref.read(updateProvider.notifier).checkIfDue());
    if (ref.read(authProvider) != AuthState.loggedIn) return;
    ref.read(todayProvider.notifier).refresh();
    if (ref.read(sessionExpiredProvider)) unawaited(_recovery.recover());
    ref.read(pageRefreshProvider.notifier).bump();
    if (checkSession) {
      // Hlavní stránka hned ukáže, jestli přihlášení ještě platí.
      unawaited(ref.read(dashboardResourceProvider).refresh(force: true));
    }
    _preload();
  }

  @override
  Widget build(BuildContext context) {
    final mode = ref.watch(settingsProvider.select((s) => s.themeMode));
    final auth = ref.watch(authProvider);
    ref.listen(authProvider, (prev, next) {
      if (next == AuthState.loggedIn) _onLoggedIn();
      if (next == AuthState.loggingOut || next == AuthState.loggedOut) {
        _keepAlive?.stop();
        _keepAlive = null;
        _recovery.cancel();
        ref.read(preloaderProvider).cancel();
      }
    });
    ref.listen(sessionExpiredProvider, (prev, next) {
      if (next && ref.read(authProvider) == AuthState.loggedIn) {
        unawaited(_recovery.recover());
      }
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
      home: FadeIn(
        key: ValueKey(switch (auth) {
          AuthState.loggedIn => 'shell',
          AuthState.loggedOut => 'login',
          _ => 'splash',
        }),
        child: switch (auth) {
          AuthState.unknown || AuthState.loggingOut => const Scaffold(),
          AuthState.loggedOut => const LoginScreen(),
          AuthState.loggedIn => const AppShell(),
        },
      ),
    );
  }
}
