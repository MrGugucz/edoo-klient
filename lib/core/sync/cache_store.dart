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

  Future<void> write(String key, Object? json) async {
    await dir.create(recursive: true);
    final f = _file(key);
    // Unikátní dočasný soubor: dva souběžné zápisy téhož klíče se nepoperou.
    final tmp = File(
      '${f.path}.${DateTime.now().microsecondsSinceEpoch}'
      '-${_seq++}.tmp',
    );
    await tmp.writeAsString(
      jsonEncode({'fetchedAt': DateTime.now().toIso8601String(), 'json': json}),
    );
    await tmp.rename(f.path);
  }

  Future<void> clear() async {
    if (!await dir.exists()) return;
    await for (final e in dir.list()) {
      await e.delete(recursive: true);
    }
  }
}
