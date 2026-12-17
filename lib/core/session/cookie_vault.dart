import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class StoredCookie {
  StoredCookie({
    required this.name,
    required this.value,
    required this.domain,
    this.path = '/',
    this.expires,
    this.httpOnly = false,
    this.secure = false,
  });

  final String name;
  final String value;
  final String domain;
  final String path;
  final DateTime? expires;
  final bool httpOnly;
  final bool secure;

  Map<String, Object?> toJson() => {
        'name': name,
        'value': value,
        'domain': domain,
        'path': path,
        'expires': expires?.toIso8601String(),
        'httpOnly': httpOnly,
        'secure': secure,
      };

  factory StoredCookie.fromJson(Map<String, Object?> j) => StoredCookie(
        name: j['name']! as String,
        value: j['value']! as String,
        domain: j['domain']! as String,
        path: (j['path'] as String?) ?? '/',
        expires: j['expires'] == null
            ? null
            : DateTime.parse(j['expires']! as String),
        httpOnly: (j['httpOnly'] as bool?) ?? false,
        secure: (j['secure'] as bool?) ?? false,
      );

  /// Platí cookie pro daný host (přesná shoda nebo nadřazená doména).
  bool matchesHost(String host) {
    final d = domain.startsWith('.') ? domain.substring(1) : domain;
    return host == d || host.endsWith('.$d');
  }
}

/// Úložiště cookies převzatých z přihlašovacího webview.
abstract class CookieVault {
  Future<List<StoredCookie>> load();
  Future<void> save(List<StoredCookie> cookies);
  Future<void> clear();
  Future<String?> userAgent();
  Future<void> setUserAgent(String ua);
}

class SecureCookieVault implements CookieVault {
  SecureCookieVault([FlutterSecureStorage? storage])
      : _s = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _s;

  static const _kCookies = 'cookies';
  static const _kUa = 'user_agent';

  @override
  Future<List<StoredCookie>> load() async {
    final raw = await _s.read(key: _kCookies);
    if (raw == null) return [];
    return (jsonDecode(raw) as List)
        .map((e) => StoredCookie.fromJson((e as Map).cast()))
        .toList();
  }

  @override
  Future<void> save(List<StoredCookie> cookies) => _s.write(
      key: _kCookies,
      value: jsonEncode(cookies.map((c) => c.toJson()).toList()));

  @override
  Future<void> clear() async {
    await _s.delete(key: _kCookies);
  }

  @override
  Future<String?> userAgent() => _s.read(key: _kUa);

  @override
  Future<void> setUserAgent(String ua) => _s.write(key: _kUa, value: ua);
}
