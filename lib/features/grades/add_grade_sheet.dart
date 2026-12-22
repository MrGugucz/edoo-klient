import 'package:material_ui/material_ui.dart';

import 'grade_models.dart';

/// 1, 1-, 1/2, 2+, 2, … 5 (krok 0,25 jako na webu).
final _marks = <(String, double)>[
  for (var v = 1.0; v <= 5; v += 0.25) (gradeLabel(v), v),
];

String fmtWeight(double w) {
  final s = w.toString();
  return (s.endsWith('.0') ? s.substring(0, s.length - 2) : s).replaceAll(
    '.',
    ',',
  );
}

/// Panel „Přidat známku“: hodnota a váha (z vah předmětu nebo vlastní).
/// Vrací (hodnota, váha), nebo null při zrušení.
Future<(double, double)?> showAddGradeSheet(
  BuildContext context,
  List<double> usedWeights,
) {
  return showModalBottomSheet<(double, double)>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => _AddGrade(usedWeights: usedWeights),
  );
}

class _AddGrade extends StatefulWidget {
  const _AddGrade({required this.usedWeights});
  final List<double> usedWeights;

  @override
  State<_AddGrade> createState() => _AddGradeState();
}

class _AddGradeState extends State<_AddGrade> {
  double _value = 1;
  late double? _weight = widget.usedWeights.isEmpty
      ? null
      : widget.usedWeights.first;
  bool _customWeight = false;
  final _custom = TextEditingController();

  double? get _effectiveWeight => _customWeight
      ? double.tryParse(_custom.text.replaceAll(',', '.'))
      : _weight;

  @override
  void dispose() {
    _custom.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final weights = widget.usedWeights.isEmpty
        ? const [1.0, 0.6, 0.4, 0.2]
        : widget.usedWeights;
    final w = _effectiveWeight;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          20 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Přidat známku',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            const Text('Jen pro výpočet, server ji neuvidí.'),
            const SizedBox(height: 16),
            const Text('Známka'),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (label, v) in _marks)
                  ChoiceChip(
                    label: Text(label),
                    selected: _value == v,
                    onSelected: (_) => setState(() => _value = v),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            const Text('Váha'),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final x in weights)
                  ChoiceChip(
                    label: Text(fmtWeight(x)),
                    selected: !_customWeight && _weight == x,
                    onSelected: (_) => setState(() {
                      _customWeight = false;
                      _weight = x;
                    }),
                  ),
                ChoiceChip(
                  label: const Text('Vlastní'),
                  selected: _customWeight,
                  onSelected: (_) => setState(() => _customWeight = true),
                ),
              ],
            ),
            if (_customWeight)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: TextField(
                  controller: _custom,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Váha, např. 0,5',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: w == null || w <= 0
                    ? null
                    : () => Navigator.of(context).pop((_value, w)),
                child: const Text('Přidat'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
