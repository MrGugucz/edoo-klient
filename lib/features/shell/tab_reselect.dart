import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// Přepnutí na záložku, které patří daná cesta (např. z Přehledu).
class TabSwitcher extends InheritedWidget {
  const TabSwitcher({super.key, required this.select, required super.child});

  /// Vrací false, když cesta vlastní záložku nemá.
  final bool Function(String path) select;

  static bool Function(String path)? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<TabSwitcher>()?.select;

  @override
  bool updateShouldNotify(TabSwitcher old) => false;
}

/// Signál „uživatel znovu klepl na už vybranou záložku“. Obrazovka v
/// záložce se má vrátit na začátek (web na výchozí adresu, seznam nahoru).
class TabReselect extends InheritedNotifier<ValueNotifier<int>> {
  const TabReselect({
    super.key,
    required ValueNotifier<int> super.notifier,
    required super.child,
  });

  /// Bez závislosti (nepřestavuje widget) – volající si přidá listener.
  static ValueListenable<int>? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<TabReselect>()?.notifier;
}
