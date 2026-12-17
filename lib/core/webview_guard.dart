import 'package:flutter_inappwebview/flutter_inappwebview.dart';

// Plugin flutter_inappwebview na Windows padá na neobsloužené žádosti
// o oprávnění (Edookit žádá o oznámení) a na otevírání nových oken.
// Každé webview v aplikaci proto musí mít tyto obsluhy.

Future<PermissionResponse?> denyPermissions(
        InAppWebViewController _, PermissionRequest req) async =>
    PermissionResponse(
        resources: req.resources, action: PermissionResponseAction.DENY);

Future<bool?> blockNewWindows(
        InAppWebViewController _, CreateWindowAction _) async =>
    false;
