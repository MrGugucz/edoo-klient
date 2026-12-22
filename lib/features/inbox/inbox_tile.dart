import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../ui/edoo_box.dart';
import 'inbox_models.dart';
import 'kind_icon.dart';

enum InboxAction { reply, star, archive }

String _when(DateTime d) {
  final date = '${d.day}. ${d.month}. ${d.year}';
  return d.hour == 0 && d.minute == 0
      ? date
      : '$date, ${d.hour}:${d.minute.toString().padLeft(2, '0')}';
}

/// Karta položky jako ve Schránce na webu: ikona druhu v modrém rohu,
/// akce vpravo dole, na širokém okně odesílatel ve vlastním sloupci.
class InboxTile extends StatelessWidget {
  const InboxTile({
    super.key,
    required this.item,
    required this.onTap,
    this.onAction,
  });

  final InboxItem item;
  final VoidCallback onTap;

  /// null = bez akcí (Odeslané, Archiv).
  final void Function(InboxAction)? onAction;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => _card(context, box.maxWidth >= 640),
  );

  Widget _card(BuildContext context, bool wide) {
    final e = context.edoo;
    final when = item.createdAt == null ? null : _when(item.createdAt!);
    const text = TextStyle(fontSize: 15, height: 1.3);

    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(right: wide ? 0 : 56),
          child: Text(
            item.title,
            style: const TextStyle(
              fontSize: 18,
              height: 1.25,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Text(item.typeLabel, style: text),
        if (item.due != null) Text(item.due!, style: text),
        if (item.preview.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              item.preview,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: text,
            ),
          ),
        if (item.mark != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              item.mark!,
              style: TextStyle(fontSize: 18, color: e.gradeNormal),
            ),
          ),
        if (item.needsAction)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Čeká na vyřízení',
              style: TextStyle(
                fontSize: 15,
                color: e.changed,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    );

    return EdooBox(
      onTap: onTap,
      child: Stack(
        children: [
          // Modrý roh s ikonou druhu.
          Positioned(
            top: 0,
            right: 0,
            child: Container(
              width: 60,
              height: 60,
              alignment: const Alignment(0.35, -0.35),
              decoration: BoxDecoration(
                color: paleBlue(context),
                borderRadius: const BorderRadius.only(
                  bottomLeft: Radius.circular(60),
                ),
              ),
              child: KindIcon(item.kind),
            ),
          ),
          if (item.unread)
            const Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: ColoredBox(
                color: Color(0xFFFFB03A),
                child: SizedBox(width: 4),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: left),
                      const SizedBox(width: 16),
                      SizedBox(
                        width: 190,
                        child: Text(
                          [item.sender, ?when].join('\n'),
                          style: const TextStyle(fontSize: 15, height: 1.7),
                        ),
                      ),
                      const SizedBox(width: 60),
                    ],
                  )
                else ...[
                  left,
                  const SizedBox(height: 14),
                  Text([item.sender, ?when].join(', '), style: text),
                ],
                if (onAction == null)
                  const SizedBox(height: 8)
                else
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (item.replyHref != null)
                        _action('Odpovědět', Icons.undo, InboxAction.reply),
                      _action(
                        'Archivovat',
                        Icons.inventory_2_outlined,
                        InboxAction.archive,
                      ),
                      _action(
                        item.starred ? 'Odepnout' : 'Připnout na hlavní panel',
                        item.starred ? Icons.push_pin : Icons.push_pin_outlined,
                        InboxAction.star,
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _action(String tip, IconData icon, InboxAction a) => Builder(
    builder: (context) => IconButton(
      tooltip: tip,
      visualDensity: VisualDensity.compact,
      icon: Icon(icon, size: 21, color: context.edoo.accent),
      onPressed: () => onAction!(a),
    ),
  );
}
