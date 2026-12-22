import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';

// Formátování zprávy se píše značkami v textu (**tučně**, *kurzíva*,
// __podtrženě__, řádky „- “ a „1. “) – vkládají je tlačítka a editor je rovnou
// zobrazuje. Při odeslání z nich vznikne HTML jako z editoru na webu.

const _escape = HtmlEscape(HtmlEscapeMode.attribute);

/// Značka platí jen na hranici slova, aby „5*3*2“ zůstalo, jak je.
RegExp _pair(String m) {
  final e = RegExp.escape(m);
  return RegExp(
    '(?<![\\p{L}\\p{N}_*])$e(?=[^\\s*_])(.+?)(?<=[^\\s*_])$e'
    r'(?![\p{L}\p{N}_*])',
    unicode: true,
  );
}

final _bold = _pair('**'), _italic = _pair('*'), _under = _pair('__');
final _bullet = RegExp(r'^- (.*)$'), _number = RegExp(r'^\d+\. (.*)$');

String _inline(String s) => _escape
    .convert(s)
    .replaceAllMapped(_bold, (m) => '<strong>${m[1]}</strong>')
    .replaceAllMapped(_under, (m) => '<u>${m[1]}</u>')
    .replaceAllMapped(_italic, (m) => '<em>${m[1]}</em>');

/// Text se značkami → HTML zprávy. Nic z textu neprojde jako vlastní HTML.
String textToHtml(String text, [String quoteHtml = '']) {
  final out = StringBuffer();
  String? list;
  void open(String? tag) {
    if (tag == list) return;
    if (list != null) out.write('</$list>');
    if (tag != null) out.write('<$tag>');
    list = tag;
  }

  for (final line in text.trimRight().split(RegExp(r'\r?\n'))) {
    final b = _bullet.firstMatch(line), n = _number.firstMatch(line);
    if (b != null || n != null) {
      open(b != null ? 'ul' : 'ol');
      out.write('<li>${_inline((b ?? n)![1]!)}</li>');
    } else {
      open(null);
      out.write(
        line.trim().isEmpty ? '<p><br></p>' : '<p>${_inline(line)}</p>',
      );
    }
  }
  open(null);
  return '$out$quoteHtml';
}

/// Obalí výběr značkou, nebo ji odebere, když tam už je.
TextEditingValue toggleWrap(TextEditingValue v, String m) {
  final s = v.selection.isValid
      ? v.selection
      : TextSelection.collapsed(offset: v.text.length);
  final before = s.textBefore(v.text), after = s.textAfter(v.text);
  final inside = s.textInside(v.text);
  if (before.endsWith(m) && after.startsWith(m)) {
    return TextEditingValue(
      text:
          before.substring(0, before.length - m.length) +
          inside +
          after.substring(m.length),
      selection: TextSelection(
        baseOffset: s.start - m.length,
        extentOffset: s.end - m.length,
      ),
    );
  }
  return TextEditingValue(
    text: '$before$m$inside$m$after',
    selection: TextSelection(
      baseOffset: s.start + m.length,
      extentOffset: s.end + m.length,
    ),
  );
}

/// Udělá z vybraných řádků seznam, nebo ho zruší.
TextEditingValue toggleList(TextEditingValue v, {required bool ordered}) {
  final t = v.text;
  final s = v.selection.isValid
      ? v.selection
      : TextSelection.collapsed(offset: t.length);
  final start = s.start == 0 ? 0 : t.lastIndexOf('\n', s.start - 1) + 1;
  var end = t.indexOf('\n', s.end);
  if (end < 0) end = t.length;
  final lines = t.substring(start, end).split('\n');
  final mine = ordered ? _number : _bullet;
  final remove = lines.every(mine.hasMatch);
  var i = 0;
  final changed = [
    for (final l in lines)
      if (remove)
        mine.firstMatch(l)![1]!
      else
        '${ordered ? '${++i}.' : '-'} '
            '${(_bullet.firstMatch(l) ?? _number.firstMatch(l))?[1] ?? l}',
  ].join('\n');
  return TextEditingValue(
    text: t.replaceRange(start, end, changed),
    selection: lines.length > 1
        ? TextSelection(baseOffset: start, extentOffset: start + changed.length)
        : TextSelection.collapsed(offset: start + changed.length),
  );
}

/// Textové pole, které značky rovnou ukazuje jako formátování.
class MarkupController extends TextEditingController {
  MarkupController({super.text});

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final mark = TextStyle(color: context.edoo.muted);
    List<InlineSpan> parse(String s, List<(RegExp, int, TextStyle)> rules) {
      if (rules.isEmpty) return [TextSpan(text: s)];
      final (rx, len, st) = rules.first;
      final rest = rules.sublist(1);
      final out = <InlineSpan>[];
      var pos = 0;
      for (final m in rx.allMatches(s)) {
        out
          ..addAll(parse(s.substring(pos, m.start), rest))
          ..add(
            TextSpan(text: s.substring(m.start, m.start + len), style: mark),
          )
          ..add(TextSpan(style: st, children: parse(m[1]!, rest)))
          ..add(TextSpan(text: s.substring(m.end - len, m.end), style: mark));
        pos = m.end;
      }
      return out..addAll(parse(s.substring(pos), rest));
    }

    return TextSpan(
      style: style,
      children: parse(text, [
        (_bold, 2, const TextStyle(fontWeight: FontWeight.w700)),
        (_under, 2, const TextStyle(decoration: TextDecoration.underline)),
        (_italic, 1, const TextStyle(fontStyle: FontStyle.italic)),
      ]),
    );
  }
}
