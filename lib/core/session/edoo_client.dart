import 'package:dio/dio.dart';

import '../../features/login/login_detector.dart';
import 'cookie_vault.dart';

class SessionExpiredException implements Exception {
  @override
  String toString() => 'SessionExpiredException';
}

/// HTTP klient pro stránky školy. Cookies drží v [CookieVault], redirecty
/// prochází ručně, aby se neztratily cookies z mezikroků.
class EdooClient {
  EdooClient({required this.host, required this.vault, Dio? dio})
    : _dio = dio ?? Dio(BaseOptions(baseUrl: 'https://$host'));

  final String host;
  final CookieVault vault;
  final Dio _dio;

  static const _maxRedirects = 5;

  Future<String> getHtml(String pathAndQuery) async {
    var uri = Uri.parse('https://$host').resolve(pathAndQuery);
    for (var i = 0; i <= _maxRedirects; i++) {
      final res = await _send(uri, 'GET');
      final location = res.headers.value('location');
      if (res.statusCode != null &&
          res.statusCode! >= 300 &&
          res.statusCode! < 400 &&
          location != null) {
        uri = uri.resolve(location);
        if (uri.host != host) throw SessionExpiredException();
        continue;
      }
      final body = (res.data ?? '').toString();
      if (isLoginRedirect(uri, host, body)) throw SessionExpiredException();
      return body;
    }
    throw DioException(
      requestOptions: RequestOptions(path: pathAndQuery),
      message: 'Příliš mnoho přesměrování',
    );
  }

  Future<String> postForm(String path, Map<String, String> fields) async {
    final uri = Uri.parse('https://$host').resolve(path);
    final res = await _send(uri, 'POST', data: fields, form: true);
    final location = res.headers.value('location');
    if (location != null) {
      return getHtml(uri.resolve(location).toString());
    }
    final body = (res.data ?? '').toString();
    if (isLoginRedirect(uri, host, body)) throw SessionExpiredException();
    return body;
  }

  Future<void> extendSession() async {
    await _send(Uri.parse('https://$host/oidc/extendSession'), 'POST');
  }

  Future<Response<dynamic>> _send(
    Uri uri,
    String method, {
    Object? data,
    bool form = false,
  }) async {
    final cookies = (await vault.load())
        .where((c) => c.matchesHost(uri.host))
        .toList();
    final ua = await vault.userAgent();
    final res = await _dio.request<dynamic>(
      uri.hasAuthority && uri.host == host
          ? uri.toString().substring('https://$host'.length)
          : uri.toString(),
      data: data,
      options: Options(
        method: method,
        followRedirects: false,
        validateStatus: (s) => s != null && s < 400,
        responseType: ResponseType.plain,
        contentType: form ? Headers.formUrlEncodedContentType : null,
        headers: {
          if (cookies.isNotEmpty)
            'cookie': cookies.map((c) => '${c.name}=${c.value}').join('; '),
          'user-agent': ?ua,
        },
      ),
    );
    await _mergeSetCookies(res.headers['set-cookie'] ?? const []);
    return res;
  }

  Future<void> _mergeSetCookies(List<String> headers) async {
    if (headers.isEmpty) return;
    final current = await vault.load();
    for (final h in headers) {
      final parts = h.split(';');
      final kv = parts.first.split('=');
      if (kv.length < 2) continue;
      final name = kv.first.trim();
      final value = kv.sublist(1).join('=').trim();
      current.removeWhere((c) => c.name == name);
      current.add(
        StoredCookie(
          name: name,
          value: value,
          domain: host,
          httpOnly: h.toLowerCase().contains('httponly'),
          secure: h.toLowerCase().contains('secure'),
        ),
      );
    }
    await vault.save(current);
  }
}
