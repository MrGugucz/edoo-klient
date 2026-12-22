import 'package:edoo_klient/core/sync/cached_resource.dart';
import 'package:edoo_klient/core/theme.dart';
import 'package:edoo_klient/ui/status_message.dart';
import 'package:edoo_klient/ui/sync_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Widget host(Widget w) => MaterialApp(
    theme: buildTheme(Brightness.dark),
    home: Scaffold(body: w),
  );

  test('stáří dat: dnes jen čas, jinak i datum', () {
    final now = DateTime(2026, 12, 18, 20);
    expect(dataAge(DateTime(2026, 12, 18, 14, 5), now: now), '14:05');
    expect(dataAge(DateTime(2026, 12, 17, 9, 30), now: now), '17. 12. 9:30');
  });

  testWidgets('offline s daty → „Offline · data z …“', (t) async {
    final n = DateTime.now();
    final at = DateTime(n.year, n.month, n.day, 14, 5);
    await t.pumpWidget(
      host(
        SyncBar(state: ResourceState(data: 1, offline: true, fetchedAt: at)),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Offline · data z 14:05'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('offline bez dat → „Nelze se připojit“ a Zkusit znovu', (
    t,
  ) async {
    var retries = 0;
    await t.pumpWidget(
      host(
        LoadFailed(
          state: const ResourceState<int>(offline: true),
          errorText: 'Nepovedlo se',
          onRetry: () => retries++,
        ),
      ),
    );
    expect(find.text('Nelze se připojit'), findsOneWidget);
    await t.tap(find.text('Zkusit znovu'));
    expect(retries, 1);
  });

  testWidgets('chyba bez dat → vlastní text', (t) async {
    await t.pumpWidget(
      host(
        LoadFailed(
          state: const ResourceState<int>(error: 'x'),
          errorText: 'Nepovedlo se',
          onRetry: () {},
        ),
      ),
    );
    expect(find.text('Nepovedlo se'), findsOneWidget);
  });
}
