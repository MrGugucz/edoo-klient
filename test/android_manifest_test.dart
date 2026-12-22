import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('release manifest Androidu má oprávnění k internetu', () {
    // Šablona Flutteru ho dává jen do debug/profile – release APK pak
    // nenačte nic (na telefonu jen adresa školy a šedá obrazovka).
    final m = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(m, contains('android.permission.INTERNET'));
    expect(m, contains('android.permission.ACCESS_NETWORK_STATE'));
    expect(m, contains('android.permission.REQUEST_INSTALL_PACKAGES'));
    expect(m, contains('android:allowBackup="false"')); // známky do cloudu ne
  });
}
