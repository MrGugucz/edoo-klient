import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/sync/cached_resource.dart';
import 'timetable_models.dart';
import 'timetable_repository.dart';

final timetableRepositoryProvider = Provider<TimetableRepository>((ref) {
  final r = TimetableRepository(
    ref.watch(edooClientProvider),
    ref.watch(fetchQueueProvider),
    ref.watch(cacheStoreProvider),
    now: ref.watch(clockProvider),
  );
  ref.onDispose(r.dispose);
  return r;
});

/// Týden podle data pondělí. Ne podle posunu od dneška: ten se přes víkend
/// změní a obrazovka by zůstala u starého týdne.
final timetableWeekProvider =
    StreamProvider.family<ResourceState<TimetableWeek>, DateTime>(
      (ref, monday) => ref.watch(timetableRepositoryProvider).watchWeek(monday),
    );
