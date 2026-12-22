import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';

// Formátování zprávy se píše značkami v textu (**tučně**, *kurzíva*,
// __podtrženě__, řádky „- “ a „1. “) – vkládají je tlačítka a editor je rovnou
// zobrazuje. Při odeslání z nich vznikne HTML jako z editoru na webu.

const _escape = HtmlEscape(HtmlEscapeMode.attribute);

/// Pořadí = vnoření zvenku dovnitř.
const _marks = ['**', '__', '*'];
const _tags = {'**': 'strong', '__': 'u', '*': 'em'};

final _bullet = RegExp(r'^- (.*)$'), _number = RegExp(r'^\d+\. (.*)$');
final _prefix = RegExp(r'^(- |\d+\. )');
final _wordChar = RegExp(r'[\p{L}\p{N}]', unicode: true);

bool _isMark(String c) => c == '*' || c == '_';
bool _isWord(String? c) => c != null && _wordChar.hasMatch(c);
bool _isBlank(String? c) => c == null || c.trim().isEmpty;

/// Kus textu, nebo obsah uvnitř značky.
class _Node {
  _Node.text(this.text) : mark = null, children = const [];
  _Node.styled(String this.mark, this.children) : text = '';
  final String? mark;
  final String text;
  final List<_Node> children;
}

/// Rozebere jeden řádek. Značky se vždy správně vnoří; co nemá pár, zůstane
/// obyčejným textem. Otevřít jde jen na začátku slova („5*3*2“ není kurzíva).
/// [open] vrátí značky, které na konci zůstaly otevřené.
List<_Node> _parse(String s, {Set<String>? open}) {
  final stack = <(String?, List<_Node>)>[(null, [])];
  final buf = StringBuffer();
  void flush() {
    if (buf.isEmpty) return;
    stack.last.$2.add(_Node.text('$buf'));
    buf.clear();
  }

  /// Neuzavřená značka → text.
  void flatten() {
    flush();
    final (m, children) = stack.removeLast();
    stack.last.$2
      ..add(_Node.text(m!))
      ..addAll(children);
  }

  var i = 0;
  while (i < s.length) {
    if (!_isMark(s[i])) {
      buf.write(s[i++]);
      continue;
    }
    var l = i, r = i;
    while (l > 0 && _isMark(s[l - 1])) {
      l--;
    }
    while (r < s.length && _isMark(s[r])) {
      r++;
    }
    final before = l == 0 ? null : s[l - 1];
    final after = r == s.length ? null : s[r];
    final here = _marks.where((m) => s.startsWith(m, i));

    String? close;
    if (!_isBlank(before)) {
      final top = stack.last.$1;
      // „**“ za kurzívou patří vnější tučné, ne dvěma hvězdičkám kurzívy.
      var stars = 0;
      while (i + stars < s.length && s[i + stars] == '*') {
        stars++;
      }
      if (top == '*' && stars == 2 && stack.any((e) => e.$1 == '**')) {
        close = '**';
      } else if (top != null && here.contains(top)) {
        close = top;
      } else {
        close = here.where((m) => stack.any((e) => e.$1 == m)).firstOrNull;
      }
    }
    if (close != null) {
      while (stack.last.$1 != close) {
        flatten();
      }
      flush();
      final (m, children) = stack.removeLast();
      stack.last.$2.add(_Node.styled(m!, children));
      i += close.length;
      continue;
    }
    final opening = _isWord(before) || _isBlank(after)
        ? null
        : here.where((m) => stack.every((e) => e.$1 != m)).firstOrNull;
    if (opening != null) {
      flush();
      stack.add((opening, []));
      i += opening.length;
    } else {
      buf.write(s[i++]);
    }
  }
  open?.addAll(stack.map((e) => e.$1).nonNulls);
  while (stack.length > 1) {
    flatten();
  }
  flush();
  return stack.single.$2;
}

String _html(List<_Node> nodes) => [
  for (final n in nodes)
    n.mark == null
        ? _escape.convert(n.text)
        : '<${_tags[n.mark]}>${_html(n.children)}</${_tags[n.mark]}>',
].join();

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
      out.write('<li>${_html(_parse((b ?? n)![1]!))}</li>');
    } else {
      open(null);
      out.write(
        line.trim().isEmpty ? '<p><br></p>' : '<p>${_html(_parse(line))}</p>',
      );
    }
  }
  open(null);
  return '$out$quoteHtml';
}

// ---------- tlačítka

/// Značky v řadě znaků „**__“; null, když tam je i něco jiného nebo dvakrát.
Set<String>? _tokens(String run) {
  final out = <String>{};
  var i = 0;
  while (i < run.length) {
    final m = _marks.where((m) => run.startsWith(m, i)).firstOrNull;
    if (m == null || !out.add(m)) return null;
    i += m.length;
  }
  return out;
}

/// Kolik znaků značek zůstalo na řádcích jako obyčejný text.
int _literals(String text) {
  int count(List<_Node> l) => l.fold(
    0,
    (n, x) => x.mark != null
        ? n + count(x.children)
        : n + x.text.split('').where(_isMark).length,
  );
  return text.split('\n').fold(0, (n, line) => n + count(_parse(line)));
}

/// Úsek textu bez okrajových mezer, rozšířený na celá slova a s okolními
/// značkami: [a, b) je obsah, [oa, ob) i se značkami [styles].
({int oa, int a, int b, int ob, Set<String> styles})? _segment(
  String t,
  int a,
  int b,
) {
  while (a < b && _isBlank(t[a])) {
    a++;
  }
  while (b > a && _isBlank(t[b - 1])) {
    b--;
  }
  while (a > 0 && a < t.length && _isWord(t[a - 1]) && _isWord(t[a])) {
    a--;
  }
  while (b > 0 && b < t.length && _isWord(t[b - 1]) && _isWord(t[b])) {
    b++;
  }
  if (a >= b) return null;
  var ia = a, ib = b;
  while (ia < ib && _isMark(t[ia])) {
    ia++;
  }
  while (ib > ia && _isMark(t[ib - 1])) {
    ib--;
  }
  if (ia >= ib) return null;
  var oa = ia, ob = ib;
  while (oa > 0 && _isMark(t[oa - 1])) {
    oa--;
  }
  while (ob < t.length && _isMark(t[ob])) {
    ob++;
  }
  final lead = _tokens(t.substring(oa, ia));
  final trail = _tokens(t.substring(ib, ob));
  if (lead != null &&
      trail != null &&
      lead.length == trail.length &&
      lead.containsAll(trail)) {
    return (oa: oa, a: ia, b: ib, ob: ob, styles: lead);
  }
  return (oa: a, a: a, b: b, ob: b, styles: {});
}

/// Zapne nebo vypne značku na výběru (na každém řádku zvlášť). Bez výběru
/// na slově pod kurzorem, jinak pro další psaní.
TextEditingValue toggleWrap(TextEditingValue v, String m) {
  final t = v.text;
  final s = v.selection.isValid
      ? v.selection
      : TextSelection.collapsed(offset: t.length);
  if (s.isCollapsed) return _toggleAtCaret(t, s.start, m);

  final segments = <({int oa, int a, int b, int ob, Set<String> styles})>[];
  var pos = s.start;
  for (final part in s.textInside(t).split('\n')) {
    final atLineStart = pos == 0 || t[pos - 1] == '\n';
    final skip = atLineStart
        ? _prefix.firstMatch(part)?.group(0)?.length ?? 0
        : 0;
    final seg = _segment(t, pos + skip, pos + part.length);
    if (seg != null) segments.add(seg);
    pos += part.length + 1;
  }
  if (segments.isEmpty) return v;
  final remove = segments.every((x) => x.styles.contains(m));

  final out = StringBuffer();
  var copied = 0;
  int? start;
  var end = 0;
  for (final x in segments) {
    final styles = {...x.styles};
    remove ? styles.remove(m) : styles.add(m);
    final order = _marks.where(styles.contains).toList();
    out
      ..write(t.substring(copied, x.oa))
      ..write(order.join());
    start ??= out.length;
    out.write(t.substring(x.a, x.b));
    end = out.length;
    out.write(order.reversed.join());
    copied = x.ob;
  }
  out.write(t.substring(copied));
  final text = '$out';
  // Křížení s jiným formátováním by nechalo v textu holé značky.
  if (_literals(text) > _literals(t)) return v;
  return TextEditingValue(
    text: text,
    selection: TextSelection(baseOffset: start!, extentOffset: end),
  );
}

TextEditingValue _toggleAtCaret(String t, int p, String m) {
  TextEditingValue at(String text, int caret) => TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: caret),
  );
  final before = t.substring(0, p), after = t.substring(p);
  final line = before.substring(before.lastIndexOf('\n') + 1);
  final runAfter = RegExp(r'^[*_]*').firstMatch(after)!.group(0)!;
  final runBefore = RegExp(r'[*_]*$').firstMatch(line)!.group(0)!;

  // Prázdný pár „**|**“ → zrušit.
  if (runBefore.endsWith(m) &&
      runAfter.startsWith(m) &&
      runBefore.length == runAfter.length) {
    return at(
      before.substring(0, p - m.length) + after.substring(m.length),
      p - m.length,
    );
  }
  final open = <String>{};
  _parse('${line}x', open: open);
  if (open.contains(m)) {
    final i = runAfter.indexOf(m);
    if (i >= 0) return at(t, p + i + m.length); // vystoupit ven
    final trimmed = before.trimRight();
    final spaces = before.substring(trimmed.length);
    return at('$trimmed$m$spaces$after', p + m.length);
  }
  // Těsně za koncem formátování → zpátky dovnitř.
  if (_tokens(runBefore)?.contains(m) ?? false) {
    return at(t, p - runBefore.length + runBefore.lastIndexOf(m));
  }
  final prev = p == 0 ? null : t[p - 1], next = p == t.length ? null : t[p];
  if (_isWord(prev) || _isWord(next)) {
    final a = _isWord(prev) ? p - 1 : p;
    return toggleWrap(
      TextEditingValue(
        text: t,
        selection: TextSelection(baseOffset: a, extentOffset: a + 1),
      ),
      m,
    );
  }
  return at('$before$m$m$after', p + m.length);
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

  static const _styles = {
    '**': TextStyle(fontWeight: FontWeight.w700),
    '__': TextStyle(decoration: TextDecoration.underline),
    '*': TextStyle(fontStyle: FontStyle.italic),
  };

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final dim = TextStyle(color: context.edoo.muted);
    List<InlineSpan> spans(List<_Node> nodes) => [
      for (final n in nodes)
        if (n.mark == null)
          TextSpan(text: n.text)
        else ...[
          TextSpan(text: n.mark, style: dim),
          TextSpan(style: _styles[n.mark], children: spans(n.children)),
          TextSpan(text: n.mark, style: dim),
        ],
    ];

    final lines = text.split('\n');
    return TextSpan(
      style: style,
      children: [
        for (final (i, l) in lines.indexed) ...[
          if (i > 0) const TextSpan(text: '\n'),
          ...spans(_parse(l)),
        ],
      ],
    );
  }
}
