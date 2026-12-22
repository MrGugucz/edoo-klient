import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class Draft {
  const Draft({
    required this.subject,
    required this.text,
    required this.recipients,
    this.pending = false,
  });
  final String subject;
  final String text;
  final Set<String> recipients;

  /// Odesílání začalo a neví se, jak dopadlo (výpadek, zavřená aplikace).
  final bool pending;
}

/// Rozepsané zprávy (jen v zařízení). Klíč obsahuje účet, aby cizí koncept
/// neviděl někdo jiný, kdo se přihlásí po něm.
class DraftStore {
  DraftStore(this._prefs);
  final SharedPreferences _prefs;
  static const _prefix = 'draft:';

  Draft? load(String key) {
    final s = _prefs.getString('$_prefix$key');
    if (s == null) return null;
    try {
      final j = jsonDecode(s) as Map;
      return Draft(
        subject: j['s'] as String,
        text: j['t'] as String,
        recipients: (j['r'] as List).cast<String>().toSet(),
        pending: j['p'] as bool? ?? false,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> save(String key, Draft d) => _prefs.setString(
    '$_prefix$key',
    jsonEncode({
      's': d.subject,
      't': d.text,
      'r': d.recipients.toList(),
      'p': d.pending,
    }),
  );

  Future<void> remove(String key) => _prefs.remove('$_prefix$key');

  /// Všechny (odhlášení).
  Future<void> clear() async {
    for (final k in _prefs.getKeys().toList()) {
      if (k.startsWith(_prefix)) await _prefs.remove(k);
    }
  }
}
