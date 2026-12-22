import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import 'update_controller.dart';

/// Nenápadný pruh nad spodní lištou: nabídka, průběh nebo chyba aktualizace.
class UpdateBanner extends ConsumerWidget {
  const UpdateBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(updateProvider);
    final n = ref.read(updateProvider.notifier);
    final e = context.edoo;
    final busy = s.phase == UpdatePhase.downloading;
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      alignment: Alignment.topCenter,
      child: s.phase == UpdatePhase.idle
          ? const SizedBox(width: double.infinity)
          : Material(
              color: e.card,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (busy)
                    LinearProgressIndicator(
                      value: s.progress == 0 ? null : s.progress,
                      minHeight: 2,
                    )
                  else
                    Divider(height: 1, color: e.cardBorder),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
                    child: Row(
                      children: [
                        Icon(Icons.system_update, size: 20, color: e.accent),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(switch (s.phase) {
                            UpdatePhase.downloading =>
                              'Stahuji verzi ${s.info!.version}… '
                                  '${(s.progress * 100).floor()} %',
                            UpdatePhase.failed => 'Aktualizace se nepovedla',
                            _ => 'Je dostupná verze ${s.info!.version}',
                          }),
                        ),
                        if (!busy) ...[
                          FilledButton.tonal(
                            onPressed: n.start,
                            child: Text(
                              s.phase == UpdatePhase.failed
                                  ? 'Zkusit znovu'
                                  : 'Aktualizovat',
                            ),
                          ),
                          IconButton(
                            tooltip: 'Později',
                            icon: const Icon(Icons.close),
                            onPressed: n.dismiss,
                          ),
                        ] else
                          const SizedBox(height: 48),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
