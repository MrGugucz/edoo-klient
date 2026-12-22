import 'dart:io';

import 'package:dio/dio.dart';
import 'package:edoo_klient/core/session/network_error.dart';
import 'package:flutter_test/flutter_test.dart';

/// Skutečné spojení. V souboru nesmí být testWidgets – ten by HTTP nahradil
/// maketou, která na všechno odpoví 400.
void main() {
  Future<DioException> post(int port) async {
    try {
      await Dio().post<void>('http://127.0.0.1:$port/', data: 'text');
    } on DioException catch (e) {
      expect(e.response, isNull, reason: 'má jít o chybu spojení');
      return e;
    }
    fail('měla nastat chyba');
  }

  test('server přečetl požadavek a zavřel spojení → nevíme', () async {
    final s = await ServerSocket.bind('127.0.0.1', 0);
    var received = '';
    s.listen(
      (c) => c.listen((d) {
        received += String.fromCharCodes(d);
        if (received.endsWith('text')) c.destroy();
      }, onError: (_) {}),
    );
    final e = await post(s.port);
    await s.close();
    expect(received, endsWith('text'));
    expect(neverSent(e), isFalse, reason: '${e.type} ${e.error}');
  });

  test('nikdo neposlouchá → jistě neodešlo', () async {
    final s = await ServerSocket.bind('127.0.0.1', 0);
    final port = s.port;
    await s.close();
    final e = await post(port);
    expect(neverSent(e), isTrue, reason: '${e.type} ${e.error}');
  });
}
