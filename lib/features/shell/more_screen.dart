import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../login/logout.dart';
import '../settings/settings_screen.dart';
import 'menu_parser.dart';
import 'menu_provider.dart';
import 'native_routes.dart';

/// „Více“: celé menu školy tak, jak je na webu, plus nastavení aplikace.
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(menuProvider).value;
    final items = st?.data;
    return Scaffold(
      appBar: AppBar(title: const Text('Více')),
      body: RefreshIndicator(
        onRefresh: () => ref.read(menuResourceProvider).refresh(force: true),
        child: ListView(
          children: [
            if (items == null &&
                st != null &&
                !st.refreshing &&
                (st.offline || st.error != null))
              ListTile(
                leading: const Icon(Icons.cloud_off),
                title: Text(
                  st.offline
                      ? 'Nelze se připojit'
                      : 'Menu se nepodařilo načíst',
                ),
                trailing: TextButton(
                  onPressed: () =>
                      ref.read(menuResourceProvider).refresh(force: true),
                  child: const Text('Zkusit znovu'),
                ),
              )
            else if (items == null)
              for (var i = 0; i < 8; i++) const _SkeletonTile()
            else
              for (final m in items) _MenuTile(item: m),
            if (items != null && (st?.offline ?? false))
              ListTile(
                leading: const Icon(Icons.cloud_off),
                title: const Text('Offline – zobrazeno z paměti'),
                textColor: context.edoo.muted,
                iconColor: context.edoo.muted,
              ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.tune),
              title: const Text('Nastavení aplikace'),
              onTap: () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
            ),
            ListTile(
              leading: const Icon(Icons.logout),
              title: const Text('Odhlásit'),
              onTap: () => _confirmLogout(context, ref),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Odhlásit?'),
        content: const Text(
          'Smaže se přihlášení i data uložená v aplikaci včetně vlastních známek a rozepsaných zpráv.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Zrušit'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Odhlásit'),
          ),
        ],
      ),
    );
    if (ok ?? false) await ref.read(logoutProvider)();
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({required this.item});
  final MenuItem item;

  @override
  Widget build(BuildContext context) {
    if (item.children.isEmpty) {
      return ListTile(
        title: Text(item.title),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => openEdooPath(context, item.href, item.title),
      );
    }
    return ExpansionTile(
      title: Text(item.title),
      children: [
        for (final c in item.children)
          ListTile(
            contentPadding: const EdgeInsets.only(left: 32, right: 16),
            title: Text(c.title),
            onTap: () => openEdooPath(context, c.href, c.title),
          ),
      ],
    );
  }
}

class _SkeletonTile extends StatelessWidget {
  const _SkeletonTile();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: FractionallySizedBox(
        alignment: Alignment.centerLeft,
        widthFactor: 0.5,
        child: Container(
          height: 16,
          decoration: BoxDecoration(
            color: context.edoo.cardBorder,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
      ),
    );
  }
}
