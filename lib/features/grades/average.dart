import 'grade_models.dart';

/// Σ(hodnota·váha)/Σváha; null když Σváha = 0.
double? weightedAverage(Iterable<({double value, double weight})> items) {
  var sum = 0.0, w = 0.0;
  for (final i in items) {
    sum += i.value * i.weight;
    w += i.weight;
  }
  return w == 0 ? null : sum / w;
}

/// Průměr předmětu stejně jako Edookit, s volitelnými úpravami kalkulačky.
double? subjectAverage(
  SubjectGrades s, {
  Set<String> excludedIds = const {},
  List<CustomGrade> custom = const [],
}) =>
    weightedAverage([
      for (final g in s.grades)
        if (g.counts && !excludedIds.contains(g.id))
          (value: g.value!, weight: g.weight!),
      for (final c in custom) (value: c.value, weight: c.weight),
    ]);
