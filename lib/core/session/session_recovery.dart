import 'dart:async';

import '../../dev/dev_dump.dart';

/// Výsledek neviditelného přihlášení.
enum SilentLogin {
  ok,

  /// Plus4U si přihlášení nepamatuje – heslo/2FA musí zadat uživatel.
  needsUser,

  /// Není připojení; o přihlášení se nic neví.
  unreachable,
}

/// Obnova přihlášení po vypršení: nejdřív potichu, pak s uživatelem.
/// Bez připojení uživatele neodhlašuje a zkouší to později znovu.
class SessionRecovery {
  SessionRecovery({
    required this.silent,
    required this.interactive,
    required this.onRecovered,
    required this.onGivenUp,
    this.retryDelay = const Duration(seconds: 20),
  });

  final Future<SilentLogin> Function() silent;
  final Future<bool> Function() interactive;
  final void Function() onRecovered;
  final void Function() onGivenUp;
  final Duration retryDelay;

  Future<void>? _running;
  Timer? _retry;

  Future<void> recover() {
    _retry?.cancel();
    return _running ??= _recover().whenComplete(() => _running = null);
  }

  /// Zruší čekající opakování (aplikace jde na pozadí).
  void stop() => _retry?.cancel();

  Future<void> _recover() async {
    SilentLogin r;
    try {
      r = await silent();
    } catch (e) {
      devLog('relogin: tiché přihlášení selhalo $e');
      r = SilentLogin.needsUser;
    }
    devLog('relogin: tiché → ${r.name}');
    switch (r) {
      case SilentLogin.ok:
        onRecovered();
      case SilentLogin.unreachable:
        _retry = Timer(retryDelay, recover);
      case SilentLogin.needsUser:
        await interactive() ? onRecovered() : onGivenUp();
    }
  }
}
