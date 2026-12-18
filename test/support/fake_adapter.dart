import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

class FakeReply {
  FakeReply(this.status, this.body, {this.headers = const {}});
  final int status;
  final String body;
  final Map<String, List<String>> headers;
}

/// Falešný Dio adaptér: odpovědi podle "METODA cesta?dotaz", loguje požadavky.
class FakeAdapter implements HttpClientAdapter {
  final routes = <String, FakeReply Function(RequestOptions)>{};
  final log = <RequestOptions>[];

  void on(
    String method,
    String pathAndQuery,
    FakeReply Function(RequestOptions) f,
  ) => routes['$method $pathAndQuery'] = f;

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? body,
    Future<void>? cancel,
  ) async {
    log.add(o);
    final key =
        '${o.method} ${o.uri.path}${o.uri.hasQuery ? '?${o.uri.query}' : ''}';
    final f = routes[key];
    if (f == null) return ResponseBody.fromString('not found: $key', 404);
    final r = f(o);
    return ResponseBody.fromBytes(
      utf8.encode(r.body),
      r.status,
      headers: r.headers,
    );
  }

  @override
  void close({bool force = false}) {}
}
