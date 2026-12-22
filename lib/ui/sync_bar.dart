import 'package:material_ui/material_ui.dart';

import '../core/sync/cached_resource.dart';
import '../core/theme.dart';

/// Kdy se data stáhla: dnes „14:05“, jinak i s datem „17. 12. 14:05“.
String dataAge(DateTime t, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final hm = '${t.hour}:${t.minute.toString().padLeft(2, '0')}';
  final today = t.year == n.year && t.month == n.month && t.day == n.day;
  return today ? hm : '${t.day}. ${t.month}. $hm';
}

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
            : 'Offline · data z ${dataAge(s.fetchedAt!)}';
      } else if (s.error != null) {
        note =
            'Nepodařilo se obnovit · data z '
            '${s.fetchedAt == null ? '?' : dataAge(s.fetchedAt!)}';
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
