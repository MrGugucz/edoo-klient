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

/// Chyba, u které má smysl požadavek hned zopakovat. Vypršení limitu ne –
/// to už uživatel čekal dost dlouho.
bool isTransientError(Object e) =>
    isOfflineError(e) &&
    !(e is DioException &&
        (e.type == DioExceptionType.connectionTimeout ||
            e.type == DioExceptionType.receiveTimeout));
