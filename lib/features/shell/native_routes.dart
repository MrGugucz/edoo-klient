import 'package:material_ui/material_ui.dart';

import '../grades/grades_screen.dart';
import '../timetable/timetable_screen.dart';
import 'fallback_page.dart';

/// Cesty Edookitu, které mají vlastní (nativní) obrazovku. Klíč = cesta
/// bez dotazu.
final nativeRoutes = <String, WidgetBuilder>{
  '/timetable/': (_) => const TimetableScreen(),
  '/evaluation/': (_) => const GradesScreen(),
  '/evaluation/listing': (_) => const GradesScreen(initialListing: true),
};

String _norm(String path) {
  var p = Uri.parse(path).path;
  if (p.isEmpty) p = '/';
  return p;
}

WidgetBuilder? nativeRouteFor(String path) {
  final p = _norm(path);
  return nativeRoutes[p] ??
      nativeRoutes[p.endsWith('/') ? p.substring(0, p.length - 1) : '$p/'];
}

/// Otevře cestu: nativní obrazovku, pokud existuje, jinak původní web.
void openEdooPath(BuildContext context, String path, String title) {
  final native = nativeRouteFor(path);
  Navigator.of(context).push(
    MaterialPageRoute(
      builder:
          native ??
          (_) => FallbackPage(path: path, title: title, showAppBar: true),
    ),
  );
}
