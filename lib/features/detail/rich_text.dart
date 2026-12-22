import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/theme.dart';
import '../shell/page_url.dart';

/// Obrázek z textu zprávy (vyžaduje přihlášení); null = nejde zobrazit.
final htmlImageProvider = FutureProvider.autoDispose.family<Uint8List?, String>(
  (ref, src) async {
    try {
      if (src.startsWith('data:image/')) {
        return base64Decode(src.substring(src.indexOf(',') + 1));
      }
      final client = ref.watch(edooClientProvider);
      final u = Uri.parse('https://${client.host}').resolve(src);
      if (!isSafeImage(u, client.host)) return null;
      return Uint8List.fromList(await client.fetchBytes(u));
    } catch (_) {
      return null;
    }
  },
);

/// Obrázky se stahují samy, proto ze serveru školy jen skutečné soubory:
/// „obrázek“ s adresou akce nebo odhlášení by ji provedl.
bool isSafeImage(Uri u, String host) {
  if (!u.isScheme('https')) return false;
  if (u.host != host) return true; // cizí server cookies nedostane
  return isRepeatable(u, host: host) &&
      (u.path.startsWith('/handler/download/') ||
          RegExp(
            r'\.(png|jpe?g|gif|webp|bmp)$',
            caseSensitive: false,
          ).hasMatch(u.path));
}

/// Hlouběji vnořené HTML už není text od člověka; ukáže se bez formátování.
const _maxDepth = 100;

bool _tooDeep(dom.Node root) {
  final todo = [(root, 0)];
  while (todo.isNotEmpty) {
    final (n, d) = todo.removeLast();
    if (d > _maxDepth) return true;
    todo.addAll([for (final c in n.nodes) (c, d + 1)]);
  }
  return false;
}

const _hidden = {'script', 'style', 'head', 'title', 'template', 'noscript'};
const _blocks = {
  'p', 'div', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'ul', 'ol', 'li', //
  'blockquote', 'table', 'tbody', 'thead', 'tr', 'hr', 'img', 'section',
  'article', 'figure', 'pre',
};

/// Smí se odkaz otevřít? (`javascript:` a podobné ne.)
bool isSafeLink(Uri u) =>
    !u.hasScheme || const {'http', 'https', 'mailto', 'tel'}.contains(u.scheme);

/// Text zprávy z editoru Edookitu: odstavce, zvýraznění, seznamy, odkazy
/// a obrázky. Neznámé značky se vypíšou jako obyčejný text.
class RichHtml extends StatefulWidget {
  const RichHtml(this.source, {super.key, required this.onLink});
  final String source;
  final void Function(Uri) onLink;

  @override
  State<RichHtml> createState() => _RichHtmlState();
}

class _RichHtmlState extends State<RichHtml> {
  final _taps = <TapGestureRecognizer>[];

  void _clear() {
    for (final t in _taps) {
      t.dispose();
    }
    _taps.clear();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _clear();
    final root = html.parseFragment(widget.source);
    if (_tooDeep(root)) {
      return Text(widget.source.replaceAll(RegExp('<[^>]*>'), ' ').trim());
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: _children(root.nodes),
    );
  }

  /// Bloky pod sebou; text mezi nimi se spojí do vlastního odstavce.
  List<Widget> _children(List<dom.Node> nodes) {
    final out = <Widget>[];
    var inline = <InlineSpan>[];
    void flush() {
      final s = _trim(inline);
      inline = [];
      if (s.isEmpty) return;
      out.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text.rich(
            TextSpan(children: s),
            style: const TextStyle(fontSize: 15, height: 1.4),
          ),
        ),
      );
    }

    for (final n in nodes) {
      if (n is dom.Element && _hasBlock(n)) {
        flush();
        out.addAll(_block(n));
      } else {
        inline.addAll(_inline(n, const TextStyle()));
      }
    }
    flush();
    return out;
  }

  bool _hasBlock(dom.Element e) =>
      _blocks.contains(e.localName) || e.children.any(_hasBlock);

  List<Widget> _block(dom.Element e) {
    switch (e.localName) {
      case 'hr':
        return const [Divider()];
      case 'img':
        return [_Image(e.attributes['src'] ?? '')];
      case 'ul' || 'ol':
        var i = 0;
        return [
          for (final li in e.children.where((c) => c.localName == 'li'))
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 24,
                    child: Text(
                      e.localName == 'ol' ? '${++i}.' : '•',
                      style: const TextStyle(fontSize: 15, height: 1.4),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: _children(li.nodes),
                    ),
                  ),
                ],
              ),
            ),
        ];
      case 'tr':
        return [
          Wrap(
            spacing: 18,
            children: [
              for (final c in e.children)
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: _children(c.nodes),
                ),
            ],
          ),
        ];
      case 'a': // odkaz kolem obrázku nebo celého bloku
        final u = Uri.tryParse(e.attributes['href']?.trim() ?? '');
        final inside = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: _children(e.nodes),
        );
        return [
          if (u != null && isSafeLink(u))
            GestureDetector(onTap: () => widget.onLink(u), child: inside)
          else
            inside,
        ];
      case 'blockquote':
        return [
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.only(left: 12),
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(color: context.edoo.cardBorder, width: 3),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: _children(e.nodes),
            ),
          ),
        ];
      case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
        return [
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 6),
            child: Text.rich(
              TextSpan(
                children: [
                  for (final n in e.nodes)
                    ..._inline(
                      n,
                      const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ];
      default:
        return _children(e.nodes);
    }
  }

  List<InlineSpan> _inline(
    dom.Node n,
    TextStyle style, [
    GestureRecognizer? tap,
  ]) {
    if (n is dom.Text) {
      final s = n.data.replaceAll(RegExp(r'[\t\r\n ]+'), ' ');
      return s.isEmpty
          ? const []
          : [TextSpan(text: s, style: style, recognizer: tap)];
    }
    if (n is! dom.Element || _hidden.contains(n.localName)) return const [];
    var s = style;
    var t = tap;
    switch (n.localName) {
      case 'br':
        return const [TextSpan(text: '\n')];
      case 'strong' || 'b':
        s = s.copyWith(fontWeight: FontWeight.w700);
      case 'em' || 'i':
        s = s.copyWith(fontStyle: FontStyle.italic);
      case 'u':
        s = s.copyWith(decoration: TextDecoration.underline);
      case 'a':
        final u = Uri.tryParse(n.attributes['href']?.trim() ?? '');
        if (u != null && isSafeLink(u)) {
          s = s.copyWith(color: context.edoo.accent);
          t = TapGestureRecognizer()..onTap = () => widget.onLink(u);
          _taps.add(t as TapGestureRecognizer);
        }
    }
    return [for (final c in n.nodes) ..._inline(c, s, t)];
  }

  /// Bez mezer a prázdných řádků na začátku a na konci.
  List<InlineSpan> _trim(List<InlineSpan> l) {
    bool blank(InlineSpan s) => s is TextSpan && (s.text ?? '').trim().isEmpty;
    var a = 0, b = l.length;
    while (a < b && blank(l[a])) {
      a++;
    }
    while (b > a && blank(l[b - 1])) {
      b--;
    }
    return l.sublist(a, b);
  }
}

class _Image extends ConsumerWidget {
  const _Image(this.src);
  final String src;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final img = ref.watch(htmlImageProvider(src));
    final Widget missing = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.image_outlined, size: 18, color: context.edoo.muted),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            img.isLoading ? 'Načítám obrázek…' : 'Obrázek nejde zobrazit',
            style: TextStyle(color: context.edoo.muted),
          ),
        ),
      ],
    );
    final data = img.value;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: data == null
          ? missing
          : ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 700),
              child: Image.memory(
                data,
                cacheWidth: 1400, // obří fotka nesmí sníst paměť telefonu
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => missing,
              ),
            ),
    );
  }
}
