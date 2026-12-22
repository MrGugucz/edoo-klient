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
  int _generation = 0;

  Future<void> recover() {
    _retry?.cancel();
    final running = _running;
    if (running != null) return running;
    final generation = _generation;
    return _running = _recover(generation).whenComplete(() {
      if (generation == _generation) _running = null;
    });
  }

  /// Zruší čekající opakování (aplikace jde na pozadí).
  void stop() => _retry?.cancel();

  /// Zahodí i probíhající pokus (odhlášení) – jeho výsledek se ignoruje.
  void cancel() {
    stop();
    _generation++;
    _running = null;
  }

  Future<void> _recover(int generation) async {
    SilentLogin r;
    try {
      r = await silent();
    } catch (e) {
      devLog('relogin: tiché přihlášení selhalo $e');
      r = SilentLogin.needsUser;
    }
    devLog('relogin: tiché → ${r.name}');
    if (generation != _generation) return;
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
