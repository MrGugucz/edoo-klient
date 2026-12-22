import 'dart:io';

import 'package:dio/dio.dart';

/// Server není dostupný (bez sítě, mrtvé spojení po probuzení telefonu…).
bool isOfflineError(Object e) =>
    e is SocketException ||
    (e is DioException &&
        (e.type == DioExceptionType.connectionError ||
            e.type == DioExceptionType.connectionTimeout ||
            e.type == DioExceptionType.receiveTimeout ||
            e.error is IOException));

/// Chyba, u které má smysl čtení hned zopakovat: spadlé spojení nebo
/// chvilková chyba serveru (5xx). Vypršení limitu ne – to už uživatel čekal
/// dost dlouho.
bool isTransientError(Object e) {
  if (e is DioException) {
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout) {
      return false;
    }
    if ((e.response?.statusCode ?? 0) >= 500) return true;
  }
  return isOfflineError(e);
}

/// Chyby, které vznikají už při navazování spojení. Android/Linux
/// (101 síť nedostupná, 111 odmítnuto, 113 bez cesty, 7 DNS) a Windows.
const _connectErrors = {7, 101, 111, 113};
const _connectErrorsWindows = {
  1225, 1231, 1232, 10051, 10061, 10065, 11001, 11004, //
};

/// Spojení se vůbec nenavázalo – akce jistě neproběhla. Zavřené spojení
/// (`HttpException`, „connection reset“) sem nepatří: požadavek už mohl
/// odejít.
bool neverSent(Object e) {
  if (e is! DioException) return false;
  if (e.type == DioExceptionType.connectionTimeout) return true;
  final cause = e.error;
  if (cause is! SocketException) return false;
  return cause.message.startsWith('Failed host lookup') ||
      (Platform.isWindows ? _connectErrorsWindows : _connectErrors).contains(
        cause.osError?.errorCode,
      );
}

/// Akce se odeslala, ale odpověď nepřišla: mohla se provést i ne.
/// Nikdy neopakovat samo, rozhodne uživatel.
class UncertainResultException implements Exception {
  const UncertainResultException(this.cause);
  final Object cause;
  @override
  String toString() => 'UncertainResultException: $cause';
}
