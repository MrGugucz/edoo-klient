import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class Draft {
  const Draft({
    required this.subject,
    required this.text,
    required this.recipients,
  });
  final String subject;
  final String text;
  final Set<String> recipients;
}

/// Rozepsané zprávy (jen v zařízení), zvlášť pro novou a pro každou odpověď.
class DraftStore {
  DraftStore(this._prefs);
  final SharedPreferences _prefs;
  static const _prefix = 'draft:';

  Draft? load(String path) {
    final s = _prefs.getString('$_prefix$path');
    if (s == null) return null;
    try {
      final j = jsonDecode(s) as Map;
      return Draft(
        subject: j['s'] as String,
        text: j['t'] as String,
        recipients: (j['r'] as List).cast<String>().toSet(),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> save(String path, Draft d) => _prefs.setString(
    '$_prefix$path',
    jsonEncode({'s': d.subject, 't': d.text, 'r': d.recipients.toList()}),
  );

  Future<void> remove(String path) => _prefs.remove('$_prefix$path');

  /// Všechny (odhlášení).
  Future<void> clear() async {
    for (final k in _prefs.getKeys().toList()) {
      if (k.startsWith(_prefix)) await _prefs.remove(k);
    }
  }
}
