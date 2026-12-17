import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/sync/cached_resource.dart';
import 'timetable_models.dart';
import 'timetable_repository.dart';
import 'week_order.dart';

final timetableRepositoryProvider = Provider<TimetableRepository>((ref) {
  final r = TimetableRepository(
    ref.watch(edooClientProvider),
    ref.watch(fetchQueueProvider),
    ref.watch(cacheStoreProvider),
  );
  ref.onDispose(r.dispose);
  return r;
});

/// Týden podle posunu od aktuálního (0 = tento týden).
final timetableWeekProvider =
    StreamProvider.family<ResourceState<TimetableWeek>, int>(
      (ref, offset) => ref.watch(timetableRepositoryProvider).watchWeek(offset),
    );

/// Jednorázové přednačtení okolních týdnů po prvním otevření rozvrhu.
final timetablePreloadProvider = FutureProvider<void>(
  (ref) =>
      ref.watch(timetableRepositoryProvider).preloadWeeks(weekPreloadOrder()),
);
