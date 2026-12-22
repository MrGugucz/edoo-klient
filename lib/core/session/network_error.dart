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

/// Spojení selhalo dřív, než se požadavek odeslal – akce jistě neproběhla.
bool neverSent(Object e) =>
    e is DioException &&
    (e.type == DioExceptionType.connectionError ||
        e.type == DioExceptionType.connectionTimeout);

/// Akce se odeslala, ale odpověď nepřišla: mohla se provést i ne.
/// Nikdy neopakovat samo, rozhodne uživatel.
class UncertainResultException implements Exception {
  const UncertainResultException(this.cause);
  final Object cause;
  @override
  String toString() => 'UncertainResultException: $cause';
}
