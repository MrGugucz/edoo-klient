import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import 'timetable_models.dart';

/// Barva štítku písemky apod.: sytě zelená jako v Edookitu, v tmavém
/// motivu tlumenější; text vždy černý (čitelnost).
Color badgeColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xFF2FA866)
    : const Color(0xFF38D07C);

/// Akce školy (výstava, exkurze…): fialový pruh jako na webu.
class EventStrip extends StatelessWidget {
  const EventStrip(this.e, {super.key, this.onTap});
  final TimetableEvent e;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final time = e.allDay || e.start == null ? '' : '  ${e.start}–${e.end}';
    return Padding(
      padding: const EdgeInsets.all(2),
      child: Material(
        color: dark ? const Color(0xFF3B2E4A) : const Color(0xFFEEDAF9),
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: Row(
              children: [
                const Icon(Icons.event, size: 15),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${e.title}$time',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class LessonBadge extends StatelessWidget {
  const LessonBadge(this.text, {super.key, this.small = false});
  final String text;
  final bool small;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(
      horizontal: small ? 4 : 8,
      vertical: small ? 1 : 3,
    ),
    decoration: BoxDecoration(
      color: badgeColor(context),
      borderRadius: BorderRadius.circular(small ? 6 : 10),
    ),
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: Colors.black,
        fontSize: small ? 10 : 13,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

/// Spodní panel „Informace o hodině“ (obsah okna z Edookitu).
Future<void> showLessonSheet(BuildContext context, Lesson l) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) {
        final e = c.edoo;
        final lines = l.detailLines;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Informace o hodině',
                  style: Theme.of(c).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                if (l.cancelled || l.changed || l.badges.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (l.cancelled)
                          _Flag(l.cancelReason ?? 'Zrušeno', e.cancelled)
                        else if (l.changed)
                          _Flag('Změna', e.changed),
                        for (final b in l.badges) LessonBadge(b),
                      ],
                    ),
                  ),
                for (var i = 0; i < lines.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Text(
                      lines[i],
                      style: i == 0
                          ? const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            )
                          : const TextStyle(fontSize: 15),
                    ),
                  ),
                if (l.originalTeacher != null || l.originalRoom != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      [
                        if (l.originalTeacher != null)
                          'Původně: ${l.originalTeacher}',
                        if (l.originalRoom != null)
                          'Původní učebna: ${l.originalRoom}',
                      ].join(' · '),
                      style: TextStyle(color: e.muted),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );

class _Flag extends StatelessWidget {
  const _Flag(this.text, this.color);
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      border: Border.all(color: color),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(
      text,
      style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w600),
    ),
  );
}
