import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/sync/cached_resource.dart';
import '../../core/theme.dart';
import '../../ui/skeleton.dart';
import '../../ui/sync_bar.dart';
import '../shell/tab_reselect.dart';
import 'add_grade_sheet.dart';
import 'grade_models.dart';
import 'grades_repository.dart';
import 'subject_card.dart';

enum _View { subjects, listing }

/// Hodnocení: „Po předmětech“ (karty s kalkulačkou) a „Výpis“ (chronologicky).
class GradesScreen extends ConsumerStatefulWidget {
  const GradesScreen({super.key, this.initialListing = false});
  final bool initialListing;

  @override
  ConsumerState<GradesScreen> createState() => _GradesScreenState();
}

class _GradesScreenState extends ConsumerState<GradesScreen> {
  late _View _view = widget.initialListing ? _View.listing : _View.subjects;
  final _scroll = ScrollController();
  ValueListenable<int>? _reselect;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final r = TabReselect.of(context);
    if (r != _reselect) {
      _reselect?.removeListener(_top);
      _reselect = r?..addListener(_top);
    }
  }

  @override
  void dispose() {
    _reselect?.removeListener(_top);
    _scroll.dispose();
    super.dispose();
  }

  void _top() {
    if (_scroll.hasClients) {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(gradesProvider).value;
    final custom = ref.watch(customGradesProvider).value ?? const [];
    final data = st?.data;
    final resource = ref.read(gradesResourceProvider);

    Widget body;
    if (data == null) {
      final failed =
          st != null && !st.refreshing && (st.offline || st.error != null);
      body = failed
          ? ListView(
              children: [
                const SizedBox(height: 80),
                Icon(Icons.cloud_off, size: 40, color: context.edoo.muted),
                const SizedBox(height: 12),
                Center(
                  child: Text(
                    st.offline
                        ? 'Nelze se připojit'
                        : 'Hodnocení se nepodařilo načíst',
                    style: TextStyle(color: context.edoo.muted),
                  ),
                ),
                const SizedBox(height: 12),
                Center(
                  child: FilledButton.tonal(
                    onPressed: () => resource.refresh(force: true),
                    child: const Text('Zkusit znovu'),
                  ),
                ),
              ],
            )
          : Skeleton(
              child: ListView(
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(vertical: 6),
                children: [
                  for (var i = 0; i < 6; i++)
                    const Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      child: SkeletonBox(height: 104, radius: 8),
                    ),
                ],
              ),
            );
    } else if (_view == _View.subjects) {
      body = ListView(
        controller: _scroll,
        padding: const EdgeInsets.only(top: 4, bottom: 16),
        children: [
          for (final s in data.subjects)
            SubjectCard(
              key: ValueKey('${s.courseId}|${s.periodLabel}'),
              subject: s,
              custom: [
                for (final c in custom)
                  if (c.courseId == s.courseId &&
                      c.periodLabel == s.periodLabel)
                    c,
              ],
              onAddCustom: (c) =>
                  ref.read(customGradesProvider.notifier).add(c),
              onRemoveCustom: (id) =>
                  ref.read(customGradesProvider.notifier).remove(id),
            ),
        ],
      );
    } else {
      body = _Listing(data: data, controller: _scroll);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Hodnocení')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
            child: SegmentedButton<_View>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: _View.subjects,
                  label: Text('Po předmětech'),
                ),
                ButtonSegment(value: _View.listing, label: Text('Výpis')),
              ],
              selected: {_view},
              onSelectionChanged: (v) => setState(() => _view = v.first),
            ),
          ),
          SyncBar(state: st as ResourceState<Object?>?),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => resource.refresh(force: true),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: KeyedSubtree(
                  key: ValueKey('${data == null}-${_view.name}'),
                  child: body,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Listing extends StatelessWidget {
  const _Listing({required this.data, required this.controller});
  final GradesData data;
  final ScrollController controller;

  @override
  Widget build(BuildContext context) {
    final e = context.edoo;
    final codes = {for (final s in data.subjects) s.courseId: s.code};
    return ListView.separated(
      controller: controller,
      padding: const EdgeInsets.only(bottom: 16),
      itemCount: data.listing.length,
      separatorBuilder: (_, _) => const Divider(height: 1, indent: 72),
      itemBuilder: (context, i) {
        final g = data.listing[i].grade;
        final code = codes[data.listing[i].courseId] ?? '';
        final color = g.summary
            ? e.gradeSummary
            : g.value == null
            ? e.muted
            : e.gradeNormal;
        return ListTile(
          leading: SizedBox(
            width: 44,
            child: Center(
              child: Text(
                g.raw == 'Nehodnoceno' ? 'N' : g.raw,
                style: TextStyle(
                  fontSize: g.summary ? 24 : 21,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ),
          ),
          title: Text(
            g.summary
                ? 'Celkové hodnocení · ${g.topic ?? ''}'
                : (g.topic ?? '—'),
          ),
          subtitle: Text(
            [
              code,
              if (g.weight != null) 'váha ${fmtWeight(g.weight!)}',
              if (g.excluded) 'nezapočítáno',
              if (g.teacher != null) g.teacher!,
            ].join(' · '),
          ),
          trailing: g.date == null
              ? null
              : Text(
                  '${g.date!.day}. ${g.date!.month}.',
                  style: TextStyle(color: e.muted, fontSize: 12),
                ),
        );
      },
    );
  }
}

/// Pro testy a jiné obrazovky: počet započitatelných známek předmětu.
int countedGrades(SubjectGrades s) => s.grades.where((g) => g.counts).length;
