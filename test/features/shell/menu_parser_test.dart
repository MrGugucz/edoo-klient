import 'package:edoo_klient/features/shell/menu_parser.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures.dart';

void main() {
  late List<MenuItem> menu;
  setUpAll(() => menu = parseMainMenu(fixture('dashboard.html')));

  test('první položka je Hlavní panel s odkazem /', () {
    expect(menu.first.title, 'Hlavní panel');
    expect(menu.first.href, '/');
  });

  test('Hodnocení obsahuje Výpis hodnocení', () {
    final h = menu.firstWhere((m) => m.title == 'Hodnocení');
    expect(h.href, '/evaluation/');
    expect(
      h.children.map((c) => (c.title, c.href)),
      contains(('Výpis hodnocení', '/evaluation/listing')),
    );
  });

  test('Docházka má 4 děti, href je ořezaný o mezery', () {
    final d = menu.firstWhere((m) => m.title == 'Docházka');
    expect(d.href, '/attendance/');
    expect(d.children, hasLength(4));
  });

  test('Nastavení: prázdné li se přeskočí, text ořezaný', () {
    final s = menu.firstWhere((m) => m.title == 'Nastavení');
    expect(s.children.map((c) => c.title), [
      'Přihlašování',
      'Nastavení účtu',
      'Kontrola osobních údajů',
    ]);
  });

  test('žádný přepínač roků ani odhlášení', () {
    final all = [...menu, for (final m in menu) ...m.children];
    expect(all.where((m) => m.href.contains('termSelector')), isEmpty);
    expect(all.where((m) => m.href.contains('logout')), isEmpty);
  });

  test('nepřihlášená stránka → prázdné menu', () {
    expect(parseMainMenu(fixture('login_page.html')), isEmpty);
  });
}
