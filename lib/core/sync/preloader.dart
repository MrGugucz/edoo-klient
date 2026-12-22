import 'package:connectivity_plus/connectivity_plus.dart';

import '../../dev/dev_dump.dart';

/// Jeden krok přednačítání. Vrací false, když nemá smysl pokračovat
/// (offline). Delší krok se průběžně ptá `keepGoing`, jestli má běžet dál.
typedef PreloadStep = Future<bool> Function(Future<bool> Function() keepGoing);

/// Na mobilních datech jen když to uživatel povolil; wifi a kabel vždy.
bool preloadAllowed(List<ConnectivityResult> net, {required bool onCellular}) {
  final cellular =
      net.contains(ConnectivityResult.mobile) &&
      !net.contains(ConnectivityResult.wifi) &&
      !net.contains(ConnectivityResult.ethernet);
  return !cellular || onCellular;
}

/// Postupné stažení dat na pozadí po startu a po návratu do aplikace.
class Preloader {
  Preloader({required this.steps, required this.allowed});

  final List<PreloadStep> steps;
  final Future<bool> Function() allowed;

  /// Číslo běhu; [cancel] ho zvýší a starý běh se sám ukončí.
  int _generation = 0;
  Future<void>? _running;

  /// Spustí přednačítání; pokud už běží, vrátí probíhající běh.
  Future<void> run() => _running ??= _run(_generation);

  void cancel() {
    _generation++;
    _running = null;
  }

  Future<void> _run(int generation) async {
    Future<bool> keepGoing() async =>
        generation == _generation &&
        await allowed() &&
        generation == _generation;
    try {
      for (final step in steps) {
        if (!await keepGoing()) return;
        try {
          if (!await step(keepGoing)) return;
        } catch (e) {
          devLog('preload: krok selhal $e');
        }
      }
      devLog('preload: hotovo');
    } finally {
      if (generation == _generation) _running = null;
    }
  }
}
