import 'package:material_ui/material_ui.dart';

import '../compose/compose_screen.dart';
import '../dashboard/dashboard_screen.dart';
import '../detail/detail_screen.dart';
import '../grades/grades_screen.dart';
import '../inbox/inbox_repository.dart';
import '../inbox/inbox_screen.dart';
import '../timetable/timetable_screen.dart';
import 'fallback_page.dart';
import 'page_url.dart';

/// Cesty Edookitu, které mají vlastní (nativní) obrazovku. Klíč = cesta
/// bez dotazu.
typedef NativeBuilder = Widget Function(String path, String title);

Widget _detail(String path, String title) =>
    DetailScreen(path: path, title: title);

final nativeRoutes = <String, NativeBuilder>{
  '/': (_, _) => const DashboardScreen(),
  '/timetable/': (_, _) => const TimetableScreen(),
  '/evaluation/': (_, _) => const GradesScreen(),
  '/evaluation/listing': (_, _) => const GradesScreen(initialListing: true),
  '/overview/updates': (_, _) => const InboxScreen(),
  '/overview/sent': (_, _) => const InboxScreen(box: InboxBox.sent),
  '/overview/archive': (_, _) => const InboxScreen(box: InboxBox.archive),
  '/messages/new': (path, _) => ComposeScreen(path: path),
  '/messages/reply': (path, _) => ComposeScreen(path: path),
  '/messages/detail': _detail,
  '/timetable/detail': _detail,
  '/exams/detail': _detail,
  '/assignments/detail': _detail,
  '/evaluation/detail': _detail,
};

String _norm(String path) {
  var p = Uri.parse(path).path;
  if (p.isEmpty) p = '/';
  return p;
}

/// Odkaz, který něco provádí (`do=`), nativní obrazovku nemá: ta stránku
/// při výpadku načítá znovu a akce by se mohla zopakovat.
NativeBuilder? nativeRouteFor(String path) {
  if (hasAction(Uri.parse(path))) return null;
  final p = _norm(path);
  return nativeRoutes[p] ??
      nativeRoutes[p.endsWith('/') ? p.substring(0, p.length - 1) : '$p/'];
}

/// Otevře cestu: nativní obrazovku, pokud existuje, jinak původní web.
void openEdooPath(BuildContext context, String path, String title) {
  final native = nativeRouteFor(path);
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) =>
          native?.call(path, title) ??
          FallbackPage(path: path, title: title, showAppBar: true),
    ),
  );
}
