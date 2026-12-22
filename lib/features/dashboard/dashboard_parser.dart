import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

import '../../core/cz_date.dart';
import '../inbox/inbox_models.dart';
import '../inbox/inbox_parser.dart' show absolutePath;
import '../login/login_detector.dart';
import 'dashboard_models.dart';

// Hlavní panel `/` (Edookit, 2026-12). Každá škola může mít jiné boxy,
// proto chybějící box není chyba:
//   #whats-new-container, #requires-action-container – `.item-container`
//   .evaluations .list a.item – `.course`, `.date`, `.mark`
//   .trends .column – výška sloupce v %
//   .week-overview .day (stav ve třídě, popis v title), .attendance-summary td
//   .achievements .achievement-container

String _text(Element? e, String css) =>
    cleanText(e?.querySelector(css)?.text ?? '');

InboxKind _kind(Element item) {
  final c = item.querySelector('.icon')?.classes ?? const <String>{};
  for (final k in InboxKind.values) {
    if (c.contains(k.name)) return k;
  }
  return InboxKind.other;
}

List<NewsItem> _news(Element? box) => [
  for (final e in box?.querySelectorAll('.item-container') ?? <Element>[])
    if (e.querySelector('a.item')?.attributes['href'] case final href?)
      NewsItem(
        title: _text(e, '.name'),
        subtitle: _text(e, '.additional-info'),
        href: absolutePath(href),
        kind: _kind(e),
        markReadHref: e.querySelector('a.read')?.attributes['href'],
      ),
];

DayPresence _presence(Set<String> c) {
  if (c.contains('not-recorded')) return DayPresence.notRecorded;
  if (c.any((x) => x.contains('absent'))) return DayPresence.absent;
  if (c.any((x) => x.contains('event'))) return DayPresence.event;
  if (c.any((x) => x.contains('present') || x.contains('attended'))) {
    return DayPresence.present;
  }
  return DayPresence.unknown;
}

AttendanceSummary? _attendance(Element? box) {
  if (box == null) return null;
  final week = [
    for (final d in box.querySelectorAll('.week-overview .day'))
      (
        label: cleanText(d.text),
        state: _presence(d.classes.toSet()),
        note: cleanText(d.attributes['title'] ?? ''),
      ),
  ];
  final totals = [
    for (final td in box.querySelectorAll('.attendance-summary td'))
      if (int.tryParse(_text(td, '.number')) case final n?)
        (label: _text(td, '.label'), count: n),
  ];
  return week.isEmpty && totals.isEmpty
      ? null
      : AttendanceSummary(week: week, totals: totals);
}

Achievement _achievement(Element e) {
  final info = e.querySelector('.achievement-info') ?? e;
  final description = info.querySelector('.description')?.innerHtml ?? '';
  final xp = _text(info, '.xp-gained');
  return Achievement(
    name: _text(info, '.name'),
    date: _text(info, '.date'),
    tier:
        e
            .querySelector('.badge')
            ?.classes
            .where((c) => c != 'badge' && c != 'detail')
            .firstOrNull ??
        '',
    xp: xp.isEmpty ? null : xp,
    // Za prvním odstavcem bývají jen prázdné popisky.
    description: cleanText(
      html
              .parseFragment(
                description.split(RegExp(r'<br\s*/?>\s*<br\s*/?>')).first,
              )
              .text ??
          '',
    ),
  );
}

Dashboard parseDashboard(String source) {
  if (!isLoggedInPage(source)) {
    throw const FormatException('Stránka není hlavní panel');
  }
  final doc = html.parse(source);
  final news = doc.getElementById('whats-new-container');
  final unread = _news(news);
  final action = doc.getElementById('requires-action-container');
  final todo = _news(action);
  return Dashboard(
    unread: unread,
    unreadCount:
        int.tryParse(_text(news, '#unread-count-container')) ?? unread.length,
    requiresAction: todo,
    actionUnknown:
        action != null &&
        todo.isEmpty &&
        action.querySelector('.empty') == null,
    grades: [
      for (final a in doc.querySelectorAll('.evaluations .list a.item'))
        RecentGrade(
          code: _text(a, '.course'),
          date: _text(a, '.date'),
          raw: _text(a, '.mark'),
          href: absolutePath(a.attributes['href'] ?? ''),
          weight: double.tryParse(
            RegExp(r'Váha:\s*([\d.]+)')
                    .firstMatch(
                      a.querySelector('.mark [title]')?.attributes['title'] ??
                          '',
                    )
                    ?.group(1) ??
                '',
          ),
          summary: a.querySelector('.mark [style*="ea8400"]') != null,
        ),
    ],
    trends: [
      for (final c in doc.querySelectorAll('.trends .column'))
        if (RegExp(r'height:\s*([\d.]+)%')
                .firstMatch(c.attributes['style'] ?? '')
                ?.group(1)
            case final h?)
          double.parse(h) / 100,
    ],
    attendance: _attendance(doc.querySelector('.attendance-container')),
    achievements: [
      for (final e in doc.querySelectorAll(
        '.achievements .achievement-container',
      ))
        _achievement(e),
    ],
  );
}
