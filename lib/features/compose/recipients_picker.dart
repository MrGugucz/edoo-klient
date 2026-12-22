import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../inbox/inbox_screen.dart' show foldCz;
import 'compose_form.dart';

/// Výběr příjemců s hledáním podle jména i předmětu. null = beze změny.
Future<Set<String>?> pickRecipients(
  BuildContext context,
  List<Recipient> options,
  Set<String> selected,
) => showModalBottomSheet<Set<String>>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  useSafeArea: true,
  builder: (_) => _Picker(options: options, selected: selected),
);

class _Picker extends StatefulWidget {
  const _Picker({required this.options, required this.selected});
  final List<Recipient> options;
  final Set<String> selected;

  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  late final _selected = {...widget.selected};
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = foldCz(_query.trim());
    final shown = [
      for (final r in widget.options)
        if (foldCz('${r.name} ${r.note}').contains(q)) r,
    ];
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.6,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: 'Jméno nebo předmět',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (s) => setState(() => _query = s),
                    ),
                  ),
                  const SizedBox(width: 12),
                  FilledButton(
                    onPressed: () => Navigator.pop(context, _selected),
                    child: const Text('Hotovo'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: shown.isEmpty
                  ? Center(
                      child: Text(
                        'Nikdo neodpovídá',
                        style: TextStyle(color: context.edoo.muted),
                      ),
                    )
                  : ListView(
                      children: [
                        for (final r in shown)
                          CheckboxListTile(
                            value: _selected.contains(r.id),
                            title: Text(r.name),
                            subtitle: r.note.isEmpty
                                ? null
                                : Text(
                                    r.note,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                            onChanged: (on) => setState(
                              () => on!
                                  ? _selected.add(r.id)
                                  : _selected.remove(r.id),
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
