import 'dart:async';

/// Udržuje session naživu jako web (POST /oidc/extendSession).
class SessionKeepAlive {
  SessionKeepAlive(this._ping, {this.interval = const Duration(minutes: 5)});

  final Future<void> Function() _ping;
  final Duration interval;
  Timer? _timer;

  void start() {
    _timer ??= Timer.periodic(interval, (_) {
      _ping().catchError((Object _) {});
    });
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }
}
