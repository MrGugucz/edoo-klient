import 'dart:io';

import 'package:flutter/services.dart';

const _channel = MethodChannel('edoo/update');

/// Android: otevře systémový instalátor (ten ověří i podpisový klíč).
/// Windows: spustí instalátor potichu a aplikaci ukončí; instalátor ji po
/// dokončení znovu otevře.
Future<void> installUpdate(File f) async {
  if (Platform.isAndroid) {
    await _channel.invokeMethod<void>('install', f.path);
    return;
  }
  await Process.start(f.path, const [
    '/VERYSILENT',
    '/SUPPRESSMSGBOXES',
    '/NORESTART',
  ], mode: ProcessStartMode.detached);
  exit(0);
}
