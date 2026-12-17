import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

/// Položka hlavního menu Edookitu (tak, jak ho škola nastavila).
class MenuItem {
  const MenuItem(
      {required this.title, required this.href, this.children = const []});
  final String title;
  final String href;
  final List<MenuItem> children;

  Map<String, dynamic> toJson() => {
        'title': title,
        'href': href,
        'children': [for (final c in children) c.toJson()],
      };

  factory MenuItem.fromJson(Map<String, dynamic> j) => MenuItem(
        title: j['title'] as String,
        href: j['href'] as String,
        children: [
          for (final c in (j['children'] as List? ?? const []))
            MenuItem.fromJson((c as Map).cast<String, dynamic>()),
        ],
      );
}

String _text(Element a) {
  final t = a.querySelector('.link-text') ?? a;
  return t.text.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Odkaz patří do menu: interní cesta, ne odhlášení ani přepínač roků.
bool _usable(String href) =>
    href.startsWith('/') &&
    !href.startsWith('//') &&
    !href.contains('termSelector') &&
    !href.contains('logout');

/// Z `ul.main-iconed-menu`: `li` → (`a.desktop` nebo první odkaz) + `ul.submenu`.
List<MenuItem> parseMainMenu(String source) {
  final root = html.parse(source).querySelector('ul.main-iconed-menu');
  if (root == null) return const [];
  final items = <MenuItem>[];
  for (final li in root.children.where((e) => e.localName == 'li')) {
    final a = li.querySelector('a.desktop') ??
        li.children.firstWhere(
            (e) => e.localName == 'a' && e.attributes['href'] != null,
            orElse: () => Element.tag('a'));
    final href = (a.attributes['href'] ?? '').trim();
    if (!_usable(href)) continue;
    final children = <MenuItem>[
      for (final c in li.querySelectorAll('ul.submenu > li > a'))
        if (_usable((c.attributes['href'] ?? '').trim()) && _text(c).isNotEmpty)
          MenuItem(title: _text(c), href: c.attributes['href']!.trim()),
    ];
    items.add(MenuItem(title: _text(a), href: href, children: children));
  }
  return items;
}
