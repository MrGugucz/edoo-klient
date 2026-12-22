import 'dart:convert';
import 'dart:io';

class CacheEntry {
  CacheEntry(this.json, this.fetchedAt);
  final Object? json;
  final DateTime fetchedAt;
}

/// Jednoduchá trvalá cache: jeden JSON soubor na klíč.
class CacheStore {
  CacheStore(this.dir);
  final Directory dir;
  static int _seq = 0;
  bool _closed = false;

  File _file(String key) =>
      File('${dir.path}/${base64Url.encode(utf8.encode(key))}.json');

  Future<CacheEntry?> read(String key) async {
    final f = _file(key);
    if (!await f.exists()) return null;
    try {
      final m = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      return CacheEntry(m['json'], DateTime.parse(m['fetchedAt'] as String));
    } on FormatException {
      return null;
    }
  }

  /// Zápisy jdou po jednom: dva souběžné přesuny na stejný soubor Windows
  /// odmítne.
  Future<void> _last = Future.value();

  /// Dokončí rozpracované zápisy.
  Future<void> flush() => _last;

  Future<void> write(String key, Object? json, {DateTime? fetchedAt}) {
    final w = _last.then((_) => _write(key, json, fetchedAt));
    _last = w.then((_) {}, onError: (_) {});
    return w;
  }

  Future<void> _write(String key, Object? json, DateTime? fetchedAt) async {
    if (_closed) return;
    await dir.create(recursive: true);
    final f = _file(key);
    // Unikátní dočasný soubor: dva souběžné zápisy téhož klíče se nepoperou.
    final tmp = File(
      '${f.path}.${DateTime.now().microsecondsSinceEpoch}'
      '-${_seq++}.tmp',
    );
    await tmp.writeAsString(
      jsonEncode({
        'fetchedAt': (fetchedAt ?? DateTime.now()).toIso8601String(),
        'json': json,
      }),
    );
    if (_closed) {
      await tmp.delete();
      return;
    }
    await tmp.rename(f.path);
  }

  /// Smaže všechna data a další zápisy už ignoruje (odhlášení).
  Future<void> close() async {
    _closed = true;
    await flush().timeout(const Duration(seconds: 5), onTimeout: () {});
    await clear();
  }

  Future<void> clear() async {
    if (!await dir.exists()) return;
    for (final e in await dir.list().toList()) {
      try {
        await e.delete(recursive: true);
      } on FileSystemException {
        // Dočasný soubor mezitím zmizel nebo se právě přejmenoval.
        if (await e.exists()) await e.delete(recursive: true);
      }
    }
  }
}
