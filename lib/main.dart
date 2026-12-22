import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/error_report.dart';
import 'core/providers.dart';
import 'core/session/cookie_vault.dart';
import 'core/settings.dart';
import 'dev/dev_dump.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final support = await getApplicationSupportDirectory();
  installErrorReporting(support);
  devLog('main: start, support=${support.path}');
  await devExpireSessionIfRequested(SecureCookieVault());
  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        cacheDirProvider.overrideWithValue(Directory('${support.path}/cache')),
      ],
      child: const EdooApp(),
    ),
  );
}
