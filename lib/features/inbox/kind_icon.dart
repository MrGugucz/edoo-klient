import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import 'inbox_models.dart';

/// Modrá obrysová ikona druhu položky, v duchu ikon Edookitu.
class KindIcon extends StatelessWidget {
  const KindIcon(this.kind, {super.key, this.size = 26, this.color});
  final InboxKind kind;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.edoo.accent;
    if (kind == InboxKind.evaluation) {
      // List se známkou.
      return SizedBox.square(
        dimension: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(Icons.insert_drive_file_outlined, size: size, color: c),
            Padding(
              padding: EdgeInsets.only(top: size * 0.2),
              child: Text(
                '1',
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontSize: size * 0.46,
                  height: 1,
                  color: c,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      );
    }
    return Icon(
      switch (kind) {
        InboxKind.message => Icons.mail_outline,
        InboxKind.assignment => Icons.work_outline,
        InboxKind.exam => Icons.design_services_outlined,
        InboxKind.event => Icons.event_outlined,
        _ => Icons.notifications_none,
      },
      size: size,
      color: c,
    );
  }
}
