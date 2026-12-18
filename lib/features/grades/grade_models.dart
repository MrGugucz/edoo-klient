/// `'1'` → 1, `'2/3'` → 2,5 (půlková), `'1-'` → 1,25, `'2+'` → 1,75,
/// `'N'`/`'Nehodnoceno'`/`''` → null.
double? parseGradeValue(String raw) {
  final s = raw.trim();
  final half = RegExp(r'^(\d)\s*/\s*(\d)$').firstMatch(s);
  if (half != null) return int.parse(half.group(1)!) + 0.5;
  final pm = RegExp(r'^(\d)\s*([+-])$').firstMatch(s);
  if (pm != null) {
    return int.parse(pm.group(1)!) + (pm.group(2) == '-' ? 0.25 : -0.25);
  }
  final whole = RegExp(r'^(\d)$').firstMatch(s);
  if (whole != null) return double.parse(whole.group(1)!);
  return null;
}

/// Hodnota → zápis jako na webu: 1 · 1- · 1/2 · 2+ · 2 …
String gradeLabel(double v) {
  final n = v.floor();
  final f = ((v - n) * 4).round();
  return switch (f) {
    1 => '$n-',
    2 => '$n/${n + 1}',
    3 => '${n + 1}+',
    _ => '$n',
  };
}

class Grade {
  const Grade({
    required this.id,
    required this.raw,
    required this.value,
    required this.weight,
    this.topic,
    this.date,
    this.summary = false,
    this.excluded = false,
    this.teacher,
  });

  final String id;
  final String raw;
  final double? value;
  final double? weight;
  final String? topic;
  final DateTime? date;
  final bool summary;
  final bool excluded;
  final String? teacher;

  /// Započítává se do průměru.
  bool get counts => !summary && !excluded && value != null && weight != null;

  Grade copyWith({String? id, DateTime? date, String? teacher}) => Grade(
    id: id ?? this.id,
    raw: raw,
    value: value,
    weight: weight,
    topic: topic,
    date: date ?? this.date,
    summary: summary,
    excluded: excluded,
    teacher: teacher ?? this.teacher,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'raw': raw,
    'value': value,
    'weight': weight,
    'topic': topic,
    'date': date?.toIso8601String(),
    'summary': summary,
    'excluded': excluded,
    'teacher': teacher,
  };

  factory Grade.fromJson(Map<String, Object?> j) => Grade(
    id: j['id']! as String,
    raw: j['raw']! as String,
    value: (j['value'] as num?)?.toDouble(),
    weight: (j['weight'] as num?)?.toDouble(),
    topic: j['topic'] as String?,
    date: j['date'] == null ? null : DateTime.parse(j['date']! as String),
    summary: (j['summary'] as bool?) ?? false,
    excluded: (j['excluded'] as bool?) ?? false,
    teacher: j['teacher'] as String?,
  );
}

class CustomGrade {
  const CustomGrade({
    required this.id,
    required this.courseId,
    required this.periodLabel,
    required this.value,
    required this.weight,
  });

  final String id;
  final String courseId;
  final String periodLabel;
  final double value;
  final double weight;

  Map<String, Object?> toJson() => {
    'id': id,
    'courseId': courseId,
    'periodLabel': periodLabel,
    'value': value,
    'weight': weight,
  };

  factory CustomGrade.fromJson(Map<String, Object?> j) => CustomGrade(
    id: j['id']! as String,
    courseId: j['courseId']! as String,
    periodLabel: j['periodLabel']! as String,
    value: (j['value']! as num).toDouble(),
    weight: (j['weight']! as num).toDouble(),
  );
}

/// Stupnice předmětu: průměr pod hranicí → známka.
class GradeScale {
  const GradeScale(this.steps);

  /// (známka, hranice) seřazeno od nejlepší; poslední známka bez hranice.
  final List<({int mark, double below})> steps;

  static const standard = GradeScale([
    (mark: 1, below: 1.5),
    (mark: 2, below: 2.5),
    (mark: 3, below: 3.5),
    (mark: 4, below: 4.5),
    (mark: 5, below: double.infinity),
  ]);

  /// Z titulku budíku: „5: Hůře než 4.5, 4: Lépe než 4.5, …, 1: Lépe než 1.5“.
  factory GradeScale.parse(String title) {
    final steps = <({int mark, double below})>[];
    int? worst;
    for (final m in RegExp(
      r'(\d+):\s*(Lépe|Hůře) než\s*(\d+(?:[.,]\d+)?)',
    ).allMatches(title)) {
      final mark = int.parse(m.group(1)!);
      if (m.group(2) == 'Hůře') {
        worst = mark;
        continue;
      }
      steps.add((
        mark: mark,
        below: double.parse(m.group(3)!.replaceAll(',', '.')),
      ));
    }
    if (steps.isEmpty) return standard;
    steps.sort((a, b) => a.below.compareTo(b.below));
    steps.add((mark: worst ?? steps.last.mark + 1, below: double.infinity));
    return GradeScale(steps);
  }

  int markFor(double avg) => steps.firstWhere((s) => avg < s.below).mark;

  Map<String, Object?> toJson() => {
    'steps': [
      for (final s in steps) [s.mark, s.below.isInfinite ? null : s.below],
    ],
  };

  factory GradeScale.fromJson(Map<String, Object?> j) => GradeScale([
    for (final s in (j['steps']! as List).cast<List>())
      (
        mark: s[0] as int,
        below: s[1] == null ? double.infinity : (s[1] as num).toDouble(),
      ),
  ]);
}

class SubjectGrades {
  const SubjectGrades({
    required this.courseId,
    required this.code,
    required this.name,
    required this.periodLabel,
    required this.scale,
    required this.grades,
    this.teacher,
    this.shownAverage,
    this.attendance = const [],
  });

  final String courseId;
  final String code;
  final String name;
  final String? teacher;
  final String periodLabel;
  final double? shownAverage;
  final GradeScale scale;
  final List<String> attendance;
  final List<Grade> grades;

  SubjectGrades withGrades(List<Grade> g) => SubjectGrades(
    courseId: courseId,
    code: code,
    name: name,
    teacher: teacher,
    periodLabel: periodLabel,
    shownAverage: shownAverage,
    scale: scale,
    attendance: attendance,
    grades: g,
  );

  Map<String, Object?> toJson() => {
    'courseId': courseId,
    'code': code,
    'name': name,
    'teacher': teacher,
    'periodLabel': periodLabel,
    'shownAverage': shownAverage,
    'scale': scale.toJson(),
    'attendance': attendance,
    'grades': grades.map((g) => g.toJson()).toList(),
  };

  factory SubjectGrades.fromJson(Map<String, Object?> j) => SubjectGrades(
    courseId: j['courseId']! as String,
    code: j['code']! as String,
    name: j['name']! as String,
    teacher: j['teacher'] as String?,
    periodLabel: j['periodLabel']! as String,
    shownAverage: (j['shownAverage'] as num?)?.toDouble(),
    scale: GradeScale.fromJson((j['scale']! as Map).cast()),
    attendance: (j['attendance']! as List).cast<String>(),
    grades: [
      for (final g in (j['grades']! as List)) Grade.fromJson((g as Map).cast()),
    ],
  );
}
