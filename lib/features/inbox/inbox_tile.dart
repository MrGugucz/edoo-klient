import 'package:material_ui/material_ui.dart';

import '../../core/cz_date.dart';
import '../../core/theme.dart';
import 'inbox_models.dart';

(IconData, Color) kindLook(InboxKind k, EdooColors e) => switch (k) {
  InboxKind.message => (Icons.mail_outline, e.accent),
  InboxKind.assignment => (Icons.home_work_outlined, const Color(0xFF9C6ADE)),
  InboxKind.exam => (Icons.edit_note, const Color(0xFF2FA866)),
  InboxKind.evaluation => (Icons.grade_outlined, e.gradeSummary),
  InboxKind.event => (Icons.event_outlined, const Color(0xFF26A5B8)),
  InboxKind.other => (Icons.notifications_none, e.muted),
};

enum InboxAction { reply, star, archive }

/// Řádek Schránky: druh, název, odesílatel, datum a začátek textu.
class InboxTile extends StatelessWidget {
  const InboxTile({
    super.key,
    required this.item,
    required this.now,
    required this.onTap,
    this.onAction,
  });

  final InboxItem item;
  final DateTime now;
  final VoidCallback onTap;

  /// null = bez nabídky (Odeslané, Archiv).
  final void Function(InboxAction)? onAction;

  @override
  Widget build(BuildContext context) {
    final e = context.edoo;
    final (icon, color) = kindLook(item.kind, e);
    final muted = TextStyle(fontSize: 12.5, color: e.muted);
    final sub = item.due ?? item.preview;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 19,
              backgroundColor: color.withValues(alpha: 0.16),
              child: item.mark == null || item.mark!.length > 3
                  ? Icon(icon, size: 21, color: color)
                  : Text(
                      item.mark!,
                      style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (item.unread)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Icon(Icons.circle, size: 9, color: e.accent),
                        ),
                      if (item.starred)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Icon(
                            Icons.push_pin,
                            size: 14,
                            color: e.gradeSummary,
                          ),
                        ),
                      Expanded(
                        child: Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: item.unread
                                ? FontWeight.w800
                                : FontWeight.w600,
                          ),
                        ),
                      ),
                      if (item.createdAt != null)
                        Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: Text(
                            shortCzDate(item.createdAt!, now),
                            style: muted,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      item.sender,
                      item.typeLabel,
                    ].where((s) => s.isNotEmpty).join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: muted,
                  ),
                  if (sub.isNotEmpty)
                    Text(
                      sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5),
                    ),
                  if (item.needsAction)
                    Text(
                      'Čeká na vyřízení',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: e.changed,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
            if (onAction == null)
              const SizedBox(width: 8)
            else
              PopupMenuButton<InboxAction>(
                tooltip: 'Možnosti',
                icon: Icon(Icons.more_vert, size: 20, color: e.muted),
                onSelected: onAction,
                itemBuilder: (_) => [
                  if (item.replyHref != null)
                    const PopupMenuItem(
                      value: InboxAction.reply,
                      child: Text('Odpovědět'),
                    ),
                  PopupMenuItem(
                    value: InboxAction.star,
                    child: Text(item.starred ? 'Odepnout' : 'Připnout'),
                  ),
                  const PopupMenuItem(
                    value: InboxAction.archive,
                    child: Text('Archivovat'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
