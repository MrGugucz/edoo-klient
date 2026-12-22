import 'package:html/parser.dart' as html;

import '../../core/cz_date.dart';
import '../inbox/inbox_parser.dart' show absolutePath;
import 'detail_models.dart';

// Detail (Edookit, 2026-12): `section.content` s nadpisem a řádky `.ft_row`
// = `.ft_c1` (popisek) + `.ft_c2` (hodnota, formátovaná v `.rich_content`).
// Název je `.detail-object-name`, prázdná hodnota „—“. Přílohy
// `.files_table ul.table_row` (`a.more` název, `a.downloadLink` stažení).

bool _empty(String s) => s.isEmpty || s == '—' || s == '-';

DetailPage parseDetail(String source) {
  final doc = html.parse(source);
  final root = doc.querySelector('section.content') ?? doc.body!;
  final all = root.querySelectorAll('.ft_row');
  if (all.isEmpty) {
    throw const FormatException('Stránka neobsahuje detail');
  }
  final name = root.querySelector('.detail-object-name');
  final rows = <DetailRow>[];
  var titleLabel = '';
  for (final r in all) {
    final value = r.querySelector('.ft_c2');
    final label = cleanText(r.querySelector('.ft_c1')?.text ?? '')
        .replaceFirst(RegExp(r':$'), '');
    if (value == null || label.isEmpty) continue;
    if (r.classes.contains('translate-container')) continue;
    if (name != null && value.contains(name)) {
      titleLabel = label;
      continue;
    }
    final text = cleanText(value.text);
    if (value.classes.contains('rich_content')) {
      if (_empty(text) && value.querySelector('img') == null) continue;
      rows.add(DetailRow(label, html: value.innerHtml.trim()));
      continue;
    }
    if (_empty(text)) continue;
    final a = value.querySelector('a[href^="/"]');
    rows.add(DetailRow(label, text: text, href: a?.attributes['href']));
  }
  final heading = cleanText(root.querySelector('h1, h2')?.text ?? 'Detail');
  final reply = root
      .querySelector('a[href*="/messages/reply"]')
      ?.attributes['href'];
  return DetailPage(
    heading: heading,
    title: name == null ? heading : cleanText(name.text),
    titleLabel: titleLabel,
    rows: rows,
    files: [
      for (final f in root.querySelectorAll('.files_table ul.table_row'))
        if (f.querySelector('a.downloadLink')?.attributes['href']
            case final href?)
          DetailFile(
            cleanText(f.querySelector('a.more')?.text ?? 'Soubor'),
            absolutePath(href),
          ),
    ],
    replyHref: reply == null ? null : absolutePath(reply),
    hasForm: root.querySelector('form') != null,
  );
}
