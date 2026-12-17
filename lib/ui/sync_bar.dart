import 'package:material_ui/material_ui.dart';

import '../core/sync/cached_resource.dart';
import '../core/theme.dart';

String _hm(DateTime t) => '${t.hour}:${t.minute.toString().padLeft(2, '0')}';

/// Tenká linka nahoře během obnovy na pozadí; štítek, když jsou data
/// jen z paměti (offline) nebo obnova selhala.
class SyncBar extends StatelessWidget {
  const SyncBar({super.key, required this.state});
  final ResourceState<Object?>? state;

  @override
  Widget build(BuildContext context) {
    final s = state;
    final muted = context.edoo.muted;
    String? note;
    if (s != null && s.data != null) {
      if (s.offline) {
        note = s.fetchedAt == null
            ? 'Offline'
            : 'Offline · data z ${_hm(s.fetchedAt!)}';
      } else if (s.error != null) {
        note =
            'Nepodařilo se obnovit · data z '
            '${s.fetchedAt == null ? '?' : _hm(s.fetchedAt!)}';
      }
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 2,
          child: (s?.refreshing ?? false)
              ? const LinearProgressIndicator(minHeight: 2)
              : null,
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          child: note == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.cloud_off, size: 14, color: muted),
                      const SizedBox(width: 6),
                      Text(note, style: TextStyle(fontSize: 12, color: muted)),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}
