import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../ui/edoo_box.dart';
import '../inbox/kind_icon.dart';
import 'badge_medal.dart';
import 'dashboard_models.dart';

// Rozměry a barvy odpovídají hlavnímu panelu Edookitu (2026-12).

const _grey = Color(0xFF8A8D95);

/// „Nepřečtené“ a „K vyřízení“.
class NewsBox extends StatelessWidget {
  const NewsBox({
    super.key,
    required this.title,
    required this.items,
    required this.emptyText,
    required this.onOpen,
    this.count = 0,
    this.corner,
    this.onRead,
    this.links = const [],
    this.notice,
  });

  final String title;
  final List<NewsItem> items;
  final String emptyText;
  final void Function(NewsItem) onOpen;
  final int count;

  /// Šedý text vpravo nahoře („Zprávy (0)“).
  final Widget? corner;
  final void Function(NewsItem)? onRead;
  final List<Widget> links;

  /// Místo „vše je vyřízené“, když obsahu nerozumíme.
  final Widget? notice;

  @override
  Widget build(BuildContext context) {
    final e = context.edoo;
    return EdooBox(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 152),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(child: BoxHeading(title)),
                        if (count > 0)
                          Container(
                            margin: const EdgeInsets.only(left: 10),
                            constraints: const BoxConstraints(
                              minWidth: 28,
                              minHeight: 28,
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFC08A),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Text(
                              '$count',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF333333),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  ?corner,
                ],
              ),
              if (items.isEmpty) ...[
                const SizedBox(height: 10),
                if (notice != null)
                  Center(child: notice)
                else ...[
                  const Center(child: BigCheck()),
                  const SizedBox(height: 6),
                  Text(
                    emptyText,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ] else
                for (final (i, n) in items.indexed) ...[
                  if (i > 0)
                    Divider(height: 1, indent: 48, color: e.cardBorder)
                  else
                    const SizedBox(height: 6),
                  InkWell(
                    onTap: () => onOpen(n),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: paleBlue(context),
                              shape: BoxShape.circle,
                            ),
                            child: KindIcon(n.kind, size: 21),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  n.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (n.subtitle.isNotEmpty)
                                  Text(
                                    n.subtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      color: _grey,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (onRead != null && n.markReadHref != null)
                            IconButton(
                              tooltip: 'Označit jako přečtené',
                              visualDensity: VisualDensity.compact,
                              icon: Icon(
                                Icons.visibility_outlined,
                                size: 22,
                                color: e.accent,
                              ),
                              onPressed: () => onRead!(n),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              if (links.isNotEmpty) ...[
                if (items.isNotEmpty) Divider(height: 9, color: e.cardBorder),
                Wrap(alignment: WrapAlignment.spaceEvenly, children: links),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Pás známek; nejnovější vpravo a hned vidět.
class GradesStrip extends StatelessWidget {
  const GradesStrip({
    super.key,
    required this.grades,
    required this.onOpen,
    required this.onAll,
    required this.linkRight,
  });

  final List<RecentGrade> grades;
  final void Function(RecentGrade) onOpen;
  final VoidCallback onAll;
  final bool linkRight;

  @override
  Widget build(BuildContext context) {
    final e = context.edoo;
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    return EdooBox(
      child: Column(
        crossAxisAlignment: linkRight
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 2, 4, 0),
            child: EdooLink(
              'Přejít na hodnocení po předmětech',
              size: 15,
              onTap: onAll,
            ),
          ),
          SizedBox(
            height: 108 * scale,
            child: ListView(
              scrollDirection: Axis.horizontal,
              reverse: true,
              children: [
                for (final g in grades.reversed)
                  InkWell(
                    onTap: () => onOpen(g),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minWidth: 56 * scale),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(5, 4, 5, 0),
                        child: Column(
                          children: [
                            Text(g.code, style: const TextStyle(fontSize: 15)),
                            Text(
                              g.date,
                              style: const TextStyle(
                                fontSize: 13,
                                color: _grey,
                              ),
                            ),
                            Expanded(child: Center(child: _mark(g, e))),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _mark(RecentGrade g, EdooColors e) {
    final none = g.raw.startsWith('Neh') || g.raw == 'N';
    return Text(
      none ? 'N' : g.raw,
      style: TextStyle(
        fontSize: g.summary ? 44 : 33,
        height: 1,
        fontWeight: g.summary ? FontWeight.w800 : FontWeight.w400,
        color: none
            ? const Color(0xFF999999)
            : g.summary
            ? e.gradeSummary
            : e.gradeNormal,
      ),
    );
  }
}

/// „Trendy v prospěchu“.
class TrendsBox extends StatelessWidget {
  const TrendsBox({super.key, required this.values, required this.onTap});
  final List<double> values;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => EdooBox(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(4, 2, 8, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          EdooLink('Trendy v prospěchu', size: 15, onTap: onTap),
          const SizedBox(height: 4),
          SizedBox(
            height: 56,
            child: Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final v in values)
                    Flexible(
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 10),
                        margin: const EdgeInsets.only(right: 4),
                        height: 56 * v.clamp(0.04, 1),
                        decoration: BoxDecoration(
                          color: const Color(0xFF00C5DE),
                          borderRadius: BorderRadius.circular(1.5),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// „Docházka“: stav dnů tohoto týdne a součty.
class AttendanceBox extends StatelessWidget {
  const AttendanceBox({super.key, required this.data, required this.onTap});
  final AttendanceSummary data;
  final VoidCallback onTap;

  static const _pink = Color(0xFFDE0067);

  Widget? _icon(DayPresence s) => switch (s) {
    DayPresence.absent => const Icon(Icons.close, size: 30, color: _pink),
    DayPresence.present => const Icon(
      Icons.check,
      size: 30,
      color: Color(0xFF3FC95F),
    ),
    DayPresence.event => const Icon(
      Icons.flag_outlined,
      size: 28,
      color: Color(0xFF00C5DE),
    ),
    DayPresence.notRecorded => const Icon(
      Icons.question_mark,
      size: 26,
      color: Color(0xFF999999),
    ),
    DayPresence.unknown => null,
  };

  @override
  Widget build(BuildContext context) {
    final line = context.edoo.cardBorder;
    return EdooBox(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 14, 0, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: BoxHeading('Docházka'),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                for (final d in data.week)
                  Expanded(
                    child: Tooltip(
                      message: d.note,
                      child: Column(
                        children: [
                          SizedBox(height: 32, child: _icon(d.state)),
                          Text(d.label, style: const TextStyle(fontSize: 15)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, t) in data.totals.indexed) ...[
                    if (i > 0) VerticalDivider(width: 1, color: line),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 14,
                        ),
                        child: Column(
                          children: [
                            Text(
                              '${t.count}',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: t.label == 'Absence' && t.count > 0
                                    ? const Color(0xFFE8669F)
                                    : null,
                              ),
                            ),
                            Text(
                              t.label,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// „Posledních 5 odznaků“.
class AchievementsBox extends StatelessWidget {
  const AchievementsBox({super.key, required this.items, required this.onAll});
  final List<Achievement> items;
  final VoidCallback onAll;

  void _show(BuildContext context, Achievement a) => showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          BadgeMedal(a.tier, size: 120),
          const SizedBox(height: 12),
          Text(
            a.name,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          Text(
            [a.date, ?a.xp].join(' · '),
            style: const TextStyle(color: _grey),
          ),
          if (a.description.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(a.description, textAlign: TextAlign.center),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('Zavřít'),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => EdooBox(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onAll,
            child: BoxHeading(
              items.length < 5
                  ? 'Odznaky'
                  : 'Posledních ${items.length} odznaků',
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 14,
            runSpacing: 12,
            children: [
              for (final a in items)
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => _show(context, a),
                  child: SizedBox(
                    width: 106,
                    child: Column(
                      children: [
                        BadgeMedal(a.tier),
                        const SizedBox(height: 4),
                        Text(
                          a.name,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          // Jako na webu bez roku; celé datum je v detailu.
                          a.date.replaceFirst(RegExp(r' \d{4}$'), ''),
                          style: const TextStyle(fontSize: 13, color: _grey),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}
