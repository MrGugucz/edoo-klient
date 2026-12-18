import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import 'add_grade_sheet.dart';
import 'average.dart';
import 'gauge.dart';
import 'grade_models.dart';

String fmtAvg(double? v) =>
    v == null ? '–' : v.toStringAsFixed(2).replaceAll('.', ',');

String _markLabel(double v) => gradeLabel(v);

String _date(DateTime d) => '${d.day}. ${d.month}.';

/// Karta předmětu jako v „Hodnocení po předmětech“ + kalkulačka:
/// klepnutí na známku ji (dočasně) vyřadí, vlastní známky se přičtou.
class SubjectCard extends StatefulWidget {
  const SubjectCard({
    super.key,
    required this.subject,
    this.custom = const [],
    this.onAddCustom,
    this.onRemoveCustom,
  });

  final SubjectGrades subject;
  final List<CustomGrade> custom;
  final ValueChanged<CustomGrade>? onAddCustom;
  final ValueChanged<String>? onRemoveCustom;

  @override
  State<SubjectCard> createState() => _SubjectCardState();
}

class _SubjectCardState extends State<SubjectCard> {
  final _excluded = <String>{};
  bool _expanded = false;

  SubjectGrades get s => widget.subject;

  void _toggle(Grade g) {
    if (!g.counts) return;
    setState(
      () => _excluded.contains(g.id)
          ? _excluded.remove(g.id)
          : _excluded.add(g.id),
    );
  }

  Future<void> _add() async {
    final used = <double>{
      for (final g in s.grades)
        if (g.weight != null) g.weight!,
    }.toList()..sort((a, b) => b.compareTo(a));
    final r = await showAddGradeSheet(context, used);
    if (r == null) return;
    widget.onAddCustom?.call(
      CustomGrade(
        id: 'c${DateTime.now().microsecondsSinceEpoch}',
        courseId: s.courseId,
        periodLabel: s.periodLabel,
        value: r.$1,
        weight: r.$2,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final e = context.edoo;
    final real = s.shownAverage ?? subjectAverage(s);
    final modified = _excluded.isNotEmpty || widget.custom.isNotEmpty;
    final calc = modified
        ? subjectAverage(s, excludedIds: _excluded, custom: widget.custom)
        : real;
    final avgText = modified
        ? '${fmtAvg(real)} → ${fmtAvg(calc)}'
        : fmtAvg(real);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => setState(() => _expanded = !_expanded),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${s.code} - ${s.name}',
                          style: TextStyle(
                            color: e.accent,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (s.teacher != null)
                          Text(
                            s.teacher!,
                            style: TextStyle(fontSize: 12, color: e.muted),
                          ),
                        if (s.attendance.isNotEmpty)
                          Text(
                            'Docházka ${s.attendance.first}',
                            style: TextStyle(fontSize: 12, color: e.muted),
                          ),
                        const SizedBox(height: 8),
                        if (s.grades.isEmpty && widget.custom.isEmpty)
                          Text('—', style: TextStyle(color: e.muted))
                        else
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.end,
                            children: [
                              for (final g in s.grades)
                                _GradeChip(
                                  g: g,
                                  struck: _excluded.contains(g.id),
                                  onTap: () => _toggle(g),
                                ),
                              for (final c in widget.custom)
                                Text(
                                  _markLabel(c.value),
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                    color: e.gradeCustom,
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    children: [
                      Gauge(value: calc),
                      const SizedBox(height: 2),
                      Text(
                        avgText,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: modified ? e.gradeCustom : null,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: _expanded ? _details(context) : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _details(BuildContext context) {
    final e = context.edoo;
    final rows = <Widget>[];
    for (final c in widget.custom.reversed) {
      rows.add(
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: Text(
            _markLabel(c.value),
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: e.gradeCustom,
            ),
          ),
          title: const Text('Vlastní známka'),
          subtitle: Text('váha ${fmtWeight(c.weight)}'),
          trailing: IconButton(
            tooltip: 'Odebrat',
            icon: const Icon(Icons.close),
            onPressed: () => widget.onRemoveCustom?.call(c.id),
          ),
        ),
      );
    }
    for (final g in s.grades.reversed) {
      final struck = _excluded.contains(g.id);
      rows.add(
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          onTap: g.counts ? () => _toggle(g) : null,
          leading: SizedBox(
            width: 44,
            child: _GradeChip(g: g, struck: struck, onTap: () => _toggle(g)),
          ),
          title: Text(
            g.summary ? 'Souhrnné hodnocení' : (g.topic ?? '—'),
            style: TextStyle(
              decoration: struck ? TextDecoration.lineThrough : null,
            ),
          ),
          subtitle: Text(
            [
              if (g.weight != null) 'váha ${fmtWeight(g.weight!)}',
              if (g.excluded) 'nezapočítáno',
              if (g.date != null) _date(g.date!),
              if (g.teacher != null) g.teacher!,
            ].join(' · '),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Divider(height: 1),
          ...rows,
          if (_excluded.isNotEmpty)
            Text(
              'Přeškrtnuté známky jsou vyřazené jen pro výpočet.',
              style: TextStyle(fontSize: 12, color: e.muted),
            ),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            onPressed: _add,
            icon: const Icon(Icons.add),
            label: const Text('Přidat známku'),
          ),
        ],
      ),
    );
  }
}

class _GradeChip extends StatelessWidget {
  const _GradeChip({
    required this.g,
    required this.struck,
    required this.onTap,
  });
  final Grade g;
  final bool struck;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final e = context.edoo;
    final color = g.summary
        ? e.gradeSummary
        : g.value == null || g.excluded
        ? e.muted
        : e.gradeNormal;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: g.counts ? onTap : null,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: g.raw == 'Nehodnoceno' ? 'N' : g.raw,
              style: TextStyle(
                fontSize: g.summary ? 22 : 18,
                fontWeight: g.summary ? FontWeight.w800 : FontWeight.w600,
                color: struck ? e.muted : color,
                decoration: struck ? TextDecoration.lineThrough : null,
              ),
            ),
            if (g.excluded)
              TextSpan(
                text: ' nez.',
                style: TextStyle(fontSize: 10, color: e.muted),
              ),
          ],
        ),
      ),
    );
  }
}
