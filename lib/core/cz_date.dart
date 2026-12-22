final _ws = RegExp(r'[\s\u00a0\u2009\u202f]+');

/// Text bez zbytečných mezer (Edookit používá i pevné a úzké).
String cleanText(String s) => s.replaceAll(_ws, ' ').trim();

final _date = RegExp(
  r'(\d{1,2})\. ?(\d{1,2})\. ?(\d{4})(?:\D{0,12}?(\d{1,2}):(\d{2}))?',
);

/// „Po 23. 11. 2026, 10:17“ → DateTime; bez roku nebo data → null.
DateTime? parseCzDate(String s) {
  final m = _date.firstMatch(cleanText(s));
  if (m == null) return null;
  return DateTime(
    int.parse(m[3]!),
    int.parse(m[2]!),
    int.parse(m[1]!),
    int.parse(m[4] ?? '0'),
    int.parse(m[5] ?? '0'),
  );
}

/// „Dnes 10:17“, „Včera“, „23. 11.“, jiný rok „23. 11. 2025“.
String shortCzDate(DateTime d, DateTime now) {
  final days = DateTime.utc(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime.utc(d.year, d.month, d.day)).inDays;
  final hm = '${d.hour}:${d.minute.toString().padLeft(2, '0')}';
  if (days == 0) return d.hour == 0 && d.minute == 0 ? 'Dnes' : 'Dnes $hm';
  if (days == 1) return 'Včera';
  final dm = '${d.day}. ${d.month}.';
  return d.year == now.year ? dm : '$dm ${d.year}';
}
