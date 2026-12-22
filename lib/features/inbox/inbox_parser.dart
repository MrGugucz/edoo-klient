import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

import '../../core/cz_date.dart';
import 'inbox_models.dart';

// /overview/updates, /overview/sent, /overview/archive (Edookit, 2026-12):
// položky = `#inbox-grid .item`; `archive-notification` je skryté oznámení
// po archivaci a `inbox-help` ukázky z průvodce. Druh je třída položky.
// Připnutá má odkaz `a.star` skrytý (místo něj je vidět `a.unstar`).

InboxKind _kind(Element e) {
  final c = e.classes;
  if (c.contains('inboxMessage') || c.contains('message')) {
    return InboxKind.message;
  }
  for (final k in [
    InboxKind.assignment,
    InboxKind.exam,
    InboxKind.evaluation,
    InboxKind.event,
  ]) {
    if (c.contains(k.name)) return k;
  }
  return InboxKind.other;
}

/// Odkazy jsou někdy bez úvodního lomítka („exams/detail?…“).
String absolutePath(String href) =>
    href.startsWith('/') || href.contains('://') ? href : '/$href';

List<InboxItem> parseInbox(String source) {
  final grid = html.parse(source).getElementById('inbox-grid');
  if (grid == null) {
    throw const FormatException('Stránka neobsahuje schránku');
  }
  final out = <InboxItem>[];
  for (final e in grid.querySelectorAll('.item')) {
    if (e.classes.contains('archive-notification') ||
        e.classes.contains('inbox-help')) {
      continue;
    }
    String text(String css) => cleanText(e.querySelector(css)?.text ?? '');
    final name = e.querySelector('.object-name a[href]');
    if (name == null) continue;

    String? id, table;
    for (final a in e.querySelectorAll('a[href*="updates-objectId="]')) {
      final q = Uri.parse(a.attributes['href']!).queryParameters;
      id = q['updates-objectId'];
      table = q['updates-objectTable'];
    }
    final time = e.querySelector('.time');
    final titled = time?.querySelector('[title]')?.attributes['title'];
    final star = e.querySelector('a.star')?.attributes['style'] ?? '';
    // `.evaluation` je i třída celé položky, proto až uvnitř sloupce.
    final mark = e.querySelector('.c2 .evaluation');
    final due = text('.duedate');
    out.add(
      InboxItem(
        objectId: id ?? absolutePath(name.attributes['href']!),
        objectTable: table ?? '',
        kind: _kind(e),
        title: cleanText(name.text),
        typeLabel: text('.object-type'),
        sender: text('.creator'),
        href: absolutePath(name.attributes['href']!),
        due: due.isEmpty ? null : due,
        preview: text('.description'),
        // „Dnes, 8:05“ má datum jen v title.
        createdAt: parseCzDate('${titled ?? ''} ${time?.text ?? ''}'),
        mark: mark == null
            ? null
            : cleanText(mark.text).replaceFirst(RegExp(r' ?nez\.$'), ''),
        weight: double.tryParse(
          RegExp(r'Váha:\s*([\d.]+)')
                  .firstMatch(
                    mark?.querySelector('span[title]')?.attributes['title'] ??
                        '',
                  )
                  ?.group(1) ??
              '',
        ),
        replyHref: switch (e.querySelector('a.reply')?.attributes['href']) {
          final h? => absolutePath(h),
          null => null,
        },
        unread: e.classes.contains('unread'),
        starred: star.replaceAll(' ', '').contains('display:none'),
        needsAction: e.querySelector('.requires-action') != null,
      ),
    );
  }
  return out;
}
