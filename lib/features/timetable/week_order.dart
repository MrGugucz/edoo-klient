/// Pořadí přednačítání týdnů: aktuální, +1, −1, pak „dva dopředu, jeden
/// zpět“: [0, 1, -1, 2, 3, -2, 4, 5, -3, …].
List<int> weekPreloadOrder({int ahead = 8, int back = 4}) {
  final out = <int>[0];
  var a = 0, b = 0, step = 1;
  while (a < ahead || b < back) {
    for (var i = 0; i < step && a < ahead; i++) {
      out.add(++a);
    }
    if (b < back) out.add(-(++b));
    step = 2;
  }
  return out;
}

int _dayNumber(DateTime d) =>
    DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000;

/// Další týdny po [lastOffset] až po týden obsahující 30. 6. konce
/// (aktuálního nebo – v létě – příštího) školního roku.
List<int> extendToSchoolYearEnd(DateTime currentMonday, int lastOffset) {
  final endYear = currentMonday.month >= 7
      ? currentMonday.year + 1
      : currentMonday.year;
  final end = DateTime(endYear, 6, 30);
  final endMonday = _dayNumber(end) - (end.weekday - 1);
  final lastOffsetNeeded = (endMonday - _dayNumber(currentMonday)) ~/ 7;
  return [for (var o = lastOffset + 1; o <= lastOffsetNeeded; o++) o];
}
