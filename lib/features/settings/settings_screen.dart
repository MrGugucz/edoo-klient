import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/error_report.dart';
import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../preload.dart';
import '../update/update_controller.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final version = ref.watch(updateServiceProvider).currentVersion;
    final notifier = ref.read(settingsProvider.notifier);
    return Scaffold(
      appBar: AppBar(title: const Text('Nastavení aplikace')),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          const _Header('Vzhled'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: SegmentedButton<AppThemeMode>(
              segments: const [
                ButtonSegment(
                  value: AppThemeMode.system,
                  icon: Icon(Icons.brightness_auto),
                  label: Text('Podle systému'),
                ),
                ButtonSegment(
                  value: AppThemeMode.light,
                  icon: Icon(Icons.light_mode),
                  label: Text('Světlý'),
                ),
                ButtonSegment(
                  value: AppThemeMode.dark,
                  icon: Icon(Icons.dark_mode),
                  label: Text('Tmavý'),
                ),
              ],
              selected: {s.themeMode},
              onSelectionChanged: (v) =>
                  notifier.update(s.copyWith(themeMode: v.first)),
            ),
          ),
          const _Header('Data'),
          SwitchListTile(
            title: const Text('Přednačítat i na mobilních datech'),
            subtitle: const Text(
              'Rozvrh a známky se stahují dopředu, dokud je aplikace otevřená.',
            ),
            value: s.preloadOnCellular,
            onChanged: (v) => notifier.update(s.copyWith(preloadOnCellular: v)),
          ),
          ListTile(
            leading: const Icon(Icons.delete_sweep_outlined),
            title: const Text('Smazat uložená data'),
            subtitle: const Text('Přihlášení zůstane, data se stáhnou znovu.'),
            onTap: () async {
              final preloader = ref.read(preloaderProvider)..cancel();
              await ref.read(localDataProvider).clear();
              unawaited(preloader.run());
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Uložená data smazána')),
                );
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.bug_report_outlined),
            title: const Text('Záznam chyb'),
            subtitle: const Text('Pro nahlášení problému – dá se zkopírovat.'),
            onTap: () => showErrorLogDialog(context),
          ),
          ListTile(
            leading: const Icon(Icons.system_update),
            title: const Text('Zkontrolovat aktualizace'),
            subtitle: Text(
              version.isEmpty
                  ? 'Vývojová verze'
                  : 'Nainstalovaná verze $version',
            ),
            enabled: version.isNotEmpty,
            onTap: () async {
              final bar = ScaffoldMessenger.of(context);
              String text;
              try {
                text = await ref.read(updateProvider.notifier).check()
                    ? 'Je dostupná nová verze – nabídka je dole'
                    : 'Máš nejnovější verzi';
              } catch (_) {
                text = 'Kontrola se nepovedla, zkus to později';
              }
              bar.showSnackBar(SnackBar(content: Text(text)));
            },
          ),
          const _Header('Škola'),
          ListTile(
            leading: const Icon(Icons.school_outlined),
            title: Text(s.schoolHost),
            subtitle: const Text(
              'Jinou školu nastavíš po odhlášení na úvodní obrazovce.',
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
    child: Text(
      text,
      style: Theme.of(context).textTheme.labelLarge
          ?.copyWith(color: context.edoo.accent),
    ),
  );
}
