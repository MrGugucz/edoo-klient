import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/native_files.dart';
import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../dev/dev_dump.dart';
import '../../ui/edoo_box.dart';
import '../../ui/skeleton.dart';
import '../../ui/status_message.dart';
import '../detail/detail_view.dart' show fileIcon;
import '../detail/rich_text.dart';
import '../inbox/inbox_repository.dart';
import '../shell/fallback_page.dart';
import '../shell/native_routes.dart';
import '../shell/page_url.dart';
import 'compose_controller.dart';
import 'compose_form.dart';
import 'draft_store.dart';
import 'markup.dart';
import 'recipients_picker.dart';

final draftStoreProvider = Provider<DraftStore>(
  (ref) => DraftStore(ref.watch(sharedPreferencesProvider)),
);

/// Systémový výběr souborů. Android vrací odkaz místo cesty, proto se
/// soubor zkopíruje do dočasné složky.
Future<List<PickedFile>> pickAttachments() async {
  final out = <PickedFile>[];
  for (final p in await FilePicker.pickFiles()) {
    final path = p.path;
    final File f;
    if (path != null) {
      f = File(path);
    } else {
      f = File('${(await newAttachmentDir()).path}/${safeFileName(p.name)}');
      await f.writeAsBytes(await p.readAsBytes());
    }
    out.add((name: p.name, file: f, size: await f.length()));
  }
  return out;
}

/// Nová zpráva nebo odpověď.
class ComposeScreen extends ConsumerStatefulWidget {
  const ComposeScreen({super.key, required this.path, this.controller});
  final String path;

  /// Jen pro testy.
  final ComposeController? controller;

  @override
  ConsumerState<ComposeScreen> createState() => _ComposeScreenState();
}

class _ComposeScreenState extends ConsumerState<ComposeScreen> {
  late final ComposeController _c;
  final _subject = TextEditingController();
  final _text = MarkupController();
  bool _left = false;

  @override
  void initState() {
    super.initState();
    // Výsledek odesílání může přijít až po zavření obrazovky.
    final expired = ref.read(sessionExpiredProvider.notifier);
    _c =
        widget.controller ??
        ComposeController(
          path: widget.path,
          client: ref.read(edooClientProvider),
          queue: ref.read(fetchQueueProvider),
          drafts: ref.read(draftStoreProvider),
          onExpired: () => expired.set(true),
        );
    _c.addListener(_onChange);
    _subject.addListener(() => _c.setSubject(_subject.text));
    _text.addListener(() => _c.setText(_text.text));
    if (_c.form == null) {
      _c.load();
    } else {
      _onChange();
    }
  }

  @override
  void dispose() {
    _c.removeListener(_onChange);
    if (widget.controller == null) _c.dispose();
    _subject.dispose();
    _text.dispose();
    super.dispose();
  }

  void _onChange() {
    if (!mounted) return;
    if (_c.phase == ComposePhase.sent) {
      _finish();
      return;
    }
    // Stažený formulář nebo koncept → do polí.
    if (_c.form != null) {
      if (_subject.text != _c.subject) _subject.text = _c.subject;
      if (_text.text != _c.text) _text.text = _c.text;
    }
    setState(() {});
  }

  void _finish() {
    if (_left) return;
    _left = true;
    ref.read(inboxRepositoryProvider).box(InboxBox.sent).refresh(force: true);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Zpráva odeslána')));
    Navigator.of(context).pop();
  }

  void _say(String s) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(s)));

  Future<void> _attach() async {
    try {
      final files = await pickAttachments();
      if (mounted && files.isNotEmpty) _c.addFiles(files);
    } catch (e) {
      devLog('compose: soubor $e');
      if (mounted) _say('Soubor se nepodařilo přidat');
    }
  }

  Future<void> _send() async {
    final problem = _c.problem;
    if (problem != null) {
      _say(problem);
      return;
    }
    FocusScope.of(context).unfocus();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Odeslat zprávu?'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Komu: ${_c.recipientNames}'),
              Text(
                _c.subject.trim(),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const Divider(),
              RichHtml(textToHtml(_c.text), onLink: (_) {}),
              if (_c.files.isNotEmpty)
                Text('Přílohy: ${_c.files.map((f) => f.name).join(', ')}'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Zrušit'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Odeslat'),
          ),
        ],
      ),
    );
    if ((ok ?? false) && mounted) await _c.send();
  }

  Future<void> _discard() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Zahodit rozepsanou zprávu?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Nechat'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Zahodit'),
          ),
        ],
      ),
    );
    if (ok ?? false) await _c.discard();
  }

  void _format(TextEditingValue Function(TextEditingValue) f) =>
      _text.value = f(_text.value);

  @override
  Widget build(BuildContext context) {
    final reply = widget.path.startsWith('/messages/reply');
    final title = reply ? 'Odpověď' : 'Nová zpráva';
    if (_c.phase == ComposePhase.unsupported) {
      return FallbackPage(path: widget.path, title: title, showAppBar: true);
    }
    final editing = _c.phase == ComposePhase.editing;
    return PopScope(
      canPop: _c.phase != ComposePhase.sending,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _say('Počkej chvilku, zpráva se právě odesílá');
      },
      child: _scaffold(context, title, editing),
    );
  }

  Widget _scaffold(BuildContext context, String title, bool editing) {
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (editing && _c.dirty)
            IconButton(
              tooltip: 'Zahodit',
              icon: const Icon(Icons.delete_outline),
              onPressed: _discard,
            ),
        ],
      ),
      body: switch (_c.phase) {
        ComposePhase.loading => const Skeleton(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              children: [
                SkeletonBox(height: 44),
                SizedBox(height: 12),
                SkeletonBox(height: 44),
                SizedBox(height: 12),
                SkeletonBox(height: 200),
              ],
            ),
          ),
        ),
        ComposePhase.unavailable => StatusMessage(
          icon: Icons.cloud_off,
          text: _c.message ?? '',
          onRetry: _c.load,
        ),
        _ => _form(context),
      },
    );
  }

  Widget _form(BuildContext context) {
    final f = _c.form;
    if (f == null) return const SizedBox.shrink();
    final e = context.edoo;
    final editing = _c.phase == ComposePhase.editing;
    return Column(
      children: [
        if (_c.phase == ComposePhase.sending)
          const LinearProgressIndicator(minHeight: 2),
        if (_c.phase == ComposePhase.uncertain) _uncertain(context),
        if (_c.message != null)
          Container(
            width: double.infinity,
            color: e.changed.withValues(alpha: 0.18),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Text(_c.message!),
          ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: EdooBox(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: _fields(context, f, editing),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _pick(ComposeForm f) async {
    final r = await pickRecipients(context, f.options, _c.recipients);
    if (r != null && mounted) _c.setRecipients(r);
  }

  /// Pole pod sebou s popisky nad nimi, jako formulář na webu.
  List<Widget> _fields(BuildContext context, ComposeForm f, bool editing) {
    final e = context.edoo;
    final line = BorderSide(
      color: Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF4A515B)
          : const Color(0xFFB9BDC2),
    );
    final frame = OutlineInputBorder(
      borderRadius: BorderRadius.circular(5),
      borderSide: line,
    );
    Widget label(String s) => Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(s, style: TextStyle(fontSize: 15, color: e.muted)),
    );
    return [
      if (f.fixedRecipient != null) ...[
        label('Příjemce:'),
        Text(
          f.fixedRecipient!,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 14),
      ],
      label(f.fixedRecipient == null ? 'Příjemci:' : 'Kopie:'),
      InkWell(
        key: const Key('recipients'),
        borderRadius: BorderRadius.circular(5),
        onTap: editing ? () => _pick(f) : null,
        child: InputDecorator(
          decoration: InputDecoration(
            isDense: true,
            contentPadding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
            border: frame,
            enabledBorder: frame,
            suffixIcon: Icon(Icons.keyboard_arrow_down, color: e.accent),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 32),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final r in f.options)
                  if (_c.recipients.contains(r.id))
                    InputChip(
                      visualDensity: VisualDensity.compact,
                      backgroundColor: paleBlue(context),
                      side: BorderSide.none,
                      label: Text(r.name),
                      onDeleted: editing
                          ? () => _c.setRecipients(
                              {..._c.recipients}..remove(r.id),
                            )
                          : null,
                    ),
              ],
            ),
          ),
        ),
      ),
      const SizedBox(height: 14),
      label('Předmět:'),
      TextField(
        key: const Key('subject'),
        controller: _subject,
        enabled: editing,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          isDense: true,
          border: frame,
          enabledBorder: frame,
        ),
      ),
      const SizedBox(height: 14),
      label('Obsah:'),
      Container(
        decoration: BoxDecoration(border: Border.fromBorderSide(line)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              children: [
                for (final (tip, icon, action) in [
                  (
                    'Tučně',
                    Icons.format_bold,
                    () => _format((v) => toggleWrap(v, '**')),
                  ),
                  (
                    'Kurzíva',
                    Icons.format_italic,
                    () => _format((v) => toggleWrap(v, '*')),
                  ),
                  (
                    'Podtržení',
                    Icons.format_underlined,
                    () => _format((v) => toggleWrap(v, '__')),
                  ),
                  (
                    'Odrážky',
                    Icons.format_list_bulleted,
                    () => _format((v) => toggleList(v, ordered: false)),
                  ),
                  (
                    'Číslování',
                    Icons.format_list_numbered,
                    () => _format((v) => toggleList(v, ordered: true)),
                  ),
                ])
                  // Ať klepnutí nesebere poli výběr.
                  ExcludeFocus(
                    child: IconButton(
                      tooltip: tip,
                      icon: Icon(icon, size: 21),
                      onPressed: editing ? action : null,
                    ),
                  ),
              ],
            ),
            Divider(height: 1, color: line.color),
            TextField(
              key: const Key('content'),
              controller: _text,
              enabled: editing,
              minLines: 8,
              maxLines: null,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                border: InputBorder.none,
                contentPadding: EdgeInsets.all(12),
              ),
            ),
          ],
        ),
      ),
      for (final (i, a) in _c.files.indexed)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(fileIcon(a.name), color: e.accent),
          title: Text(a.name),
          subtitle: Text(
            a.size < 1048576
                ? '${(a.size / 1024).ceil()} kB'
                : '${(a.size / 1048576).toStringAsFixed(1)} MB',
          ),
          trailing: IconButton(
            tooltip: 'Odebrat',
            icon: const Icon(Icons.close),
            onPressed: editing ? () => _c.removeFile(i) : null,
          ),
        ),
      TextButton.icon(
        onPressed: editing ? _attach : null,
        icon: const Icon(Icons.attach_file, size: 18),
        label: const Text(
          'Přiložit soubory…',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      if (f.quoteHtml.trim().isNotEmpty)
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text('Původní zpráva', style: TextStyle(color: e.muted)),
          children: [RichHtml(f.quoteHtml, onLink: (_) {})],
        ),
      Divider(color: e.cardBorder),
      const SizedBox(height: 4),
      FilledButton(
        key: const Key('send'),
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xFF377FEA),
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 22),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        ),
        onPressed: editing ? _send : null,
        child: const Text('Odeslat', style: TextStyle(fontSize: 16)),
      ),
    ];
  }

  Widget _uncertain(BuildContext context) => Container(
    width: double.infinity,
    color: context.edoo.changed.withValues(alpha: 0.18),
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Nevím, jestli zpráva odešla – v Odeslaných ji zatím nevidím. '
          'Než ji pošleš znovu, zkontroluj to tam.',
        ),
        Wrap(
          spacing: 8,
          children: [
            FilledButton.tonal(
              onPressed: () {
                ref
                    .read(inboxRepositoryProvider)
                    .box(InboxBox.sent)
                    .refresh(force: true);
                openEdooPath(context, '/overview/sent', 'Odeslané');
              },
              child: const Text('Zkontrolovat odeslané'),
            ),
            TextButton(
              onPressed: _c.resumeEditing,
              child: const Text('Neodešla, upravit'),
            ),
          ],
        ),
      ],
    ),
  );
}
