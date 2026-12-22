import 'dart:async';
import 'dart:collection';

import '../session/edoo_client.dart';

enum Priority { user, background }

/// Úloha zahozená přes [FetchQueue.clear].
class QueueClearedException implements Exception {}

class _Job {
  _Job(this.run, this.stateful, this.drop);
  final Future<void> Function() run;
  final bool stateful;
  final void Function() drop;

  /// Kolikrát úlohu odmítl server kvůli přihlášení.
  int rejected = 0;
}

/// Fronta požadavků na server.
///
/// Stavové úlohy (posun týdne rozvrhu, změna školního roku) běží výhradně
/// po jedné. Nestavové běží paralelně nejvýš [poolSize]. Úlohy uživatele
/// předbíhají úlohy na pozadí. Při vypršení session se fronta pozastaví,
/// úloha zůstane první na řadě a po novém přihlášení se zopakuje.
class FetchQueue {
  FetchQueue({this.poolSize = 3, this.onSessionExpired});

  final int poolSize;
  final void Function()? onSessionExpired;

  final _user = Queue<_Job>();
  final _background = Queue<_Job>();
  int _poolRunning = 0;
  bool _statefulRunning = false;
  bool _paused = false;

  bool get paused => _paused;

  void pause() => _paused = true;

  int _epoch = 0;

  /// Zahodí čekající úlohy; běžící doběhnou, ale už se neopakují
  /// a nevyvolají přihlášení (odhlášení, smazání dat).
  void clear() {
    _epoch++;
    final dropped = [..._user, ..._background];
    _user.clear();
    _background.clear();
    for (final j in dropped) {
      j.drop();
    }
  }

  void resume() {
    _paused = false;
    _pump();
  }

  Future<T> run<T>(
    Future<T> Function() job, {
    bool stateful = false,
    Priority priority = Priority.background,
  }) {
    final c = Completer<T>();
    final q = priority == Priority.user ? _user : _background;
    final epoch = _epoch;
    late final _Job j;
    j = _Job(
      () async {
        try {
          c.complete(await job());
        } on SessionExpiredException catch (e, st) {
          if (epoch != _epoch) {
            c.completeError(e, st);
            return;
          }
          if (!_paused) {
            _paused = true;
            onSessionExpired?.call();
          }
          // Ani čerstvé přihlášení nepomohlo → neopakovat donekonečna.
          if (++j.rejected >= 3) {
            c.completeError(e, st);
          } else {
            q.addFirst(j);
          }
        } catch (e, st) {
          c.completeError(e, st);
        }
      },
      stateful,
      () => c.completeError(QueueClearedException()),
    );
    q.add(j);
    _pump();
    return c.future;
  }

  void _pump() {
    if (_paused) return;
    for (final q in [_user, _background]) {
      for (final j in q.toList()) {
        if (_paused) return;
        if (j.stateful ? _statefulRunning : _poolRunning >= poolSize) continue;
        q.remove(j);
        _start(j);
      }
    }
  }

  void _start(_Job j) {
    if (j.stateful) {
      _statefulRunning = true;
    } else {
      _poolRunning++;
    }
    j.run().whenComplete(() {
      if (j.stateful) {
        _statefulRunning = false;
      } else {
        _poolRunning--;
      }
      _pump();
    });
  }
}
