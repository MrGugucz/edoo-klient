import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/settings.dart';
import '../core/sync/cached_resource.dart';
import '../core/sync/fetch_queue.dart';
import '../core/sync/preloader.dart';
import 'dashboard/dashboard_providers.dart';
import 'grades/grades_repository.dart';
import 'inbox/inbox_repository.dart';
import 'shell/menu_provider.dart';
import 'timetable/timetable_providers.dart';
import 'timetable/week_order.dart';

/// Pořadí: Přehled a menu → tento týden → hodnocení → Schránka → okolní
/// týdny → zbytek školního roku (šetrně k serveru: s pauzami a jen jednou za půl dne).
final preloaderProvider = Provider<Preloader>((ref) {
  PreloadStep resource(CachedResource<Object?> Function() get) => (_) async {
    final r = get();
    await r.refresh(priority: Priority.background);
    return !r.state.offline;
  };

  final p = Preloader(
    steps: [
      resource(() => ref.read(dashboardResourceProvider)),
      resource(() => ref.read(menuResourceProvider)), // obvykle už hotové
      (go) => ref.read(timetableRepositoryProvider).preloadWeeks(const [
        0,
      ], keepGoing: go),
      resource(() => ref.read(gradesResourceProvider)),
      resource(() => ref.read(inboxRepositoryProvider).received),
      (go) => ref
          .read(timetableRepositoryProvider)
          .preloadWeeks(
            weekPreloadOrder(),
            keepGoing: go,
            maxAge: const Duration(hours: 3),
          ),
      (go) {
        final repo = ref.read(timetableRepositoryProvider);
        return repo.preloadWeeks(
          extendToSchoolYearEnd(repo.currentMonday, 8),
          keepGoing: go,
          maxAge: const Duration(hours: 12),
          pause: const Duration(seconds: 2),
        );
      },
    ],
    allowed: () async {
      final onCellular = ref.read(settingsProvider).preloadOnCellular;
      try {
        return preloadAllowed(
          await Connectivity().checkConnectivity(),
          onCellular: onCellular,
        );
      } catch (_) {
        return onCellular; // typ připojení neznámý → řídit se nastavením
      }
    },
  );
  ref.onDispose(p.cancel);
  return p;
});
