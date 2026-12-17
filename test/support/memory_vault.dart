import 'package:edoo_klient/core/session/cookie_vault.dart';

class MemoryCookieVault implements CookieVault {
  List<StoredCookie> _cookies = [];
  String? _ua;

  @override
  Future<List<StoredCookie>> load() async => List.of(_cookies);

  @override
  Future<void> save(List<StoredCookie> cookies) async =>
      _cookies = List.of(cookies);

  @override
  Future<void> clear() async => _cookies = [];

  @override
  Future<String?> userAgent() async => _ua;

  @override
  Future<void> setUserAgent(String ua) async => _ua = ua;
}
