import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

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
