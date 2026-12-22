import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

import '../../features/login/login_detector.dart';
import 'cookie_vault.dart';
import 'network_error.dart';

class SessionExpiredException implements Exception {
  SessionExpiredException({this.serverError = false});

  /// Pozná se jen podle chyby 500, ne z přesměrování na přihlášení.
  final bool serverError;

  @override
  String toString() => 'SessionExpiredException';
}

/// HTTP klient pro stránky školy. Cookies drží v [CookieVault], redirecty
/// prochází ručně, aby se neztratily cookies z mezikroků.
class EdooClient {
  EdooClient({
    required this.host,
    required this.vault,
    Dio? dio,
    this.retryDelays = const [
      Duration(milliseconds: 400),
      Duration(milliseconds: 1500),
    ],
  }) : _dio =
           dio ??
           Dio(
             BaseOptions(
               baseUrl: 'https://$host',
               // Bez limitu by zaseknuté spojení blokovalo frontu napořád.
               connectTimeout: const Duration(seconds: 15),
               receiveTimeout: const Duration(seconds: 30),
             ),
           );

  final String host;
  final CookieVault vault;
  final Dio _dio;

  /// Akce jdou vždy po novém spojení: na starém (po probuzení telefonu
  /// mrtvém) by se zbytečně nevědělo, jestli proběhly.
  late final Dio _actions = _dio.httpClientAdapter is IOHttpClientAdapter
      ? (Dio(_dio.options)
          ..httpClientAdapter = IOHttpClientAdapter(
            createHttpClient: () => HttpClient()..idleTimeout = Duration.zero,
          ))
      : _dio;

  /// Pauzy před opakováním GET při chybě spojení. Po probuzení telefonu
  /// bývá první spojení mrtvé, i když síť funguje.
  final List<Duration> retryDelays;

  static const _maxRedirects = 5;

  Future<String> getHtml(String pathAndQuery) async {
    var uri = Uri.parse('https://$host').resolve(pathAndQuery);
    for (var i = 0; i <= _maxRedirects; i++) {
      final Response<dynamic> res;
      try {
        res = await _get(uri);
      } catch (e) {
        if (_serverError(e) && await _sessionBroken(uri)) {
          throw SessionExpiredException(serverError: true);
        }
        rethrow;
      }
      final location = res.headers.value('location');
      if (res.statusCode != null &&
          res.statusCode! >= 300 &&
          res.statusCode! < 400 &&
          location != null) {
        uri = uri.resolve(location);
        if (uri.host != host) throw SessionExpiredException();
        // Nikdy neposílat cookies nešifrovaně.
        if (!uri.isScheme('https')) uri = uri.replace(scheme: 'https');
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

  /// Provede akci na účtu (odkaz s `do=`). Odešle se právě jednou. Vrací
  /// stránku po akci, nebo null, když se akce povedla a stránka ne.
  Future<String?> act(String pathAndQuery) =>
      _once(Uri.parse('https://$host').resolve(pathAndQuery), 'GET');

  /// Odešle formulář, právě jednou. Vrací stejně jako [act].
  Future<String?> postMultipart(
    String action,
    Map<String, List<String>> fields,
    List<({String field, String name, File file})> files,
  ) async {
    final data = FormData();
    for (final e in fields.entries) {
      data.fields.addAll([for (final v in e.value) MapEntry(e.key, v)]);
    }
    for (final f in files) {
      data.files.add(
        MapEntry(
          f.field,
          await MultipartFile.fromFile(f.file.path, filename: f.name),
        ),
      );
    }
    return _once(
      Uri.parse('https://$host').resolve(action),
      'POST',
      data: data,
    );
  }

  Future<String?> _once(Uri uri, String method, {Object? data}) async {
    final Response<dynamic> res;
    try {
      res = await _send(uri, method, data: data, dio: _actions);
    } catch (e) {
      final status = e is DioException ? e.response?.statusCode : null;
      if (neverSent(e) || (status != null && status < 500)) rethrow;
      throw UncertainResultException(e);
    }
    final location = res.headers.value('location');
    if (res.statusCode! >= 300 && location != null) {
      final next = uri.resolve(location);
      if (next.host != host || next.path.startsWith('/user/login')) {
        throw SessionExpiredException();
      }
      try {
        return await getHtml(next.toString());
      } catch (_) {
        return null; // akce už proběhla
      }
    }
    final body = (res.data ?? '').toString();
    if (isLoginRedirect(uri, host, body)) throw SessionExpiredException();
    return body;
  }

  /// Stáhne přílohu do [target]. Cookies dostane jen server školy, i když
  /// přesměruje na cizí úložiště.
  Future<void> download(Uri url, File target) async {
    final data = await fetchBytes(url);
    await target.parent.create(recursive: true);
    await target.writeAsBytes(data);
  }

  /// Jako [download], ale do paměti (obrázky ve zprávách).
  Future<List<int>> fetchBytes(Uri url) async {
    var uri = url;
    for (var i = 0; i <= _maxRedirects; i++) {
      if (!uri.isScheme('https')) {
        throw ArgumentError('Nepodporovaná adresa: ${uri.scheme}');
      }
      final own = uri.host == host;
      final cookies = own
          ? (await vault.load()).where((c) => c.matchesHost(host))
          : const <StoredCookie>[];
      final ua = await vault.userAgent();
      final res = await _dio.requestUri<List<int>>(
        uri,
        options: Options(
          method: 'GET',
          followRedirects: false,
          validateStatus: (s) => s != null && s < 400,
          responseType: ResponseType.bytes,
          headers: {
            if (cookies.isNotEmpty)
              'cookie': cookies.map((c) => '${c.name}=${c.value}').join('; '),
            'user-agent': ?ua,
          },
        ),
      );
      final location = res.headers.value('location');
      if (res.statusCode! >= 300 && location != null) {
        uri = uri.resolve(location);
        if (uri.host == host && uri.path.startsWith('/user/login')) {
          throw SessionExpiredException();
        }
        continue;
      }
      return res.data ?? const [];
    }
    throw const HttpException('Příliš mnoho přesměrování');
  }

  Future<void> extendSession() async {
    await _send(Uri.parse('https://$host/oidc/extendSession'), 'POST');
  }

  static bool _serverError(Object e) =>
      e is DioException && (e.response?.statusCode ?? 0) >= 500;

  /// Přirozeně vypršelou session Edookit nepřesměruje na přihlášení, ale
  /// odpovídá na všechno „500 Server Error“. Pozná se podle toho, že nejde
  /// ani hlavní stránka, ale bez cookies server funguje.
  Future<bool> _sessionBroken(Uri failed) async {
    if ((await vault.load()).isEmpty) return false;
    if (failed.path != '/') {
      try {
        await _send(Uri.parse('https://$host/'), 'GET');
        return false; // rozbitá je jen ta jedna stránka
      } catch (e) {
        if (!_serverError(e)) return false;
      }
    }
    try {
      await _send(
        Uri.parse('https://$host/user/login'),
        'GET',
        anonymous: true,
      );
      return true;
    } catch (_) {
      return false; // výpadek celého serveru
    }
  }

  Future<Response<dynamic>> _get(Uri uri) async {
    for (final delay in retryDelays) {
      try {
        return await _send(uri, 'GET');
      } catch (e) {
        if (!isTransientError(e)) rethrow;
        // Chybu serveru zopakovat jen jednou, bývá pomalá.
        if (_serverError(e) && delay != retryDelays.first) rethrow;
        await Future<void>.delayed(delay);
      }
    }
    return _send(uri, 'GET');
  }

  Future<Response<dynamic>> _send(
    Uri uri,
    String method, {
    Object? data,
    bool anonymous = false,
    Dio? dio,
  }) async {
    final cookies = [
      if (!anonymous)
        for (final c in await vault.load())
          if (c.matchesHost(uri.host)) c,
    ];
    final ua = await vault.userAgent();
    final res = await (dio ?? _dio).request<dynamic>(
      uri.toString(),
      data: data,
      options: Options(
        method: method,
        followRedirects: false,
        validateStatus: (s) => s != null && s < 400,
        responseType: ResponseType.plain,
        headers: {
          if (cookies.isNotEmpty)
            'cookie': cookies.map((c) => '${c.name}=${c.value}').join('; '),
          'user-agent': ?ua,
        },
      ),
    );
    if (!anonymous) {
      await _mergeSetCookies(res.headers['set-cookie'] ?? const [], cookies);
    }
    return res;
  }

  /// [sent] = cookies, se kterými požadavek odešel. Když mezitím proběhlo
  /// nové přihlášení, opožděná odpověď staré session ho nesmí přepsat.
  Future<void> _mergeSetCookies(
    List<String> headers,
    List<StoredCookie> sent,
  ) async {
    if (headers.isEmpty) return;
    final current = await vault.load();
    String? valueIn(List<StoredCookie> l, String name) =>
        l.where((c) => c.name == name).firstOrNull?.value;
    final before = {for (final c in current) c.name: c.value};
    for (final h in headers) {
      final parts = h.split(';');
      final kv = parts.first.split('=');
      if (kv.length < 2) continue;
      final name = kv.first.trim();
      final value = kv.sublist(1).join('=').trim();
      if (before[name] != valueIn(sent, name)) continue;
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
