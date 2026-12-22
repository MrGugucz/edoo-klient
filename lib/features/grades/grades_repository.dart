import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../core/sync/cached_resource.dart';
import 'custom_grades_store.dart';
import 'grade_models.dart';
import 'grades_parser.dart';

/// Hodnocení po předmětech (sloučené s výpisem) + chronologický výpis.
class GradesData {
  const GradesData(this.subjects, this.listing);
  final List<SubjectGrades> subjects;
  final List<ListingEntry> listing;

  Map<String, Object?> toJson() => {
    'subjects': [for (final s in subjects) s.toJson()],
    'listing': [
      for (final e in listing) {'c': e.courseId, 'g': e.grade.toJson()},
    ],
  };

  factory GradesData.fromJson(Map<String, Object?> j) => GradesData(
    [
      for (final s in j['subjects']! as List)
        SubjectGrades.fromJson((s as Map).cast()),
    ],
    [
      for (final e in j['listing']! as List)
        ListingEntry(
          (e as Map)['c'] as String,
          Grade.fromJson((e['g'] as Map).cast()),
        ),
    ],
  );
}

/// Dvě nestavové stránky najednou, výsledek sloučený.
final gradesResourceProvider = Provider<CachedResource<GradesData>>((ref) {
  final client = ref.watch(edooClientProvider);
  return CachedResource<GradesData>(
    key: 'grades:v1',
    cache: ref.watch(cacheStoreProvider),
    queue: ref.watch(fetchQueueProvider),
    maxAge: const Duration(minutes: 10),
    fetch: () async {
      final r = await Future.wait([
        client.getHtml('/evaluation/'),
        client.getHtml('/evaluation/listing'),
      ]);
      final listing = parseListing(r[1]);
      return GradesData(mergeListing(parseSubjects(r[0]), listing), listing);
    },
    toJson: (v) => v.toJson(),
    fromJson: (j) => GradesData.fromJson((j! as Map).cast()),
  );
});

final gradesProvider = StreamProvider<ResourceState<GradesData>>(
  (ref) => ref.watch(gradesResourceProvider).watch(),
);

final customGradesStoreProvider = Provider<CustomGradesStore>(
  (ref) => CustomGradesStore(ref.watch(sharedPreferencesProvider)),
);

class CustomGradesNotifier extends AsyncNotifier<List<CustomGrade>> {
  CustomGradesStore get _store => ref.read(customGradesStoreProvider);

  @override
  Future<List<CustomGrade>> build() => _store.all();

  Future<void> add(CustomGrade g) async {
    await _store.add(g);
    state = AsyncData(await _store.all());
  }

  Future<void> clear() async {
    await _store.clear();
    state = const AsyncData([]);
  }

  Future<void> remove(String id) async {
    await _store.remove(id);
    state = AsyncData(await _store.all());
  }
}

final customGradesProvider =
    AsyncNotifierProvider<CustomGradesNotifier, List<CustomGrade>>(
      CustomGradesNotifier.new,
    );
