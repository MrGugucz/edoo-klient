import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:html/parser.dart' as html;

import '../../core/cz_date.dart';
import '../../core/session/edoo_client.dart';
import '../../core/session/network_error.dart';
import '../../core/sync/fetch_queue.dart';
import '../../dev/dev_dump.dart';
import 'compose_form.dart';
import 'draft_store.dart';
import 'markup.dart';

enum ComposePhase {
  loading,

  /// Formulář se nepodařilo stáhnout.
  unavailable,

  /// Stránce nerozumíme → původní web.
  unsupported,
  editing,
  sending,
  sent,

  /// Spojení spadlo při odesílání; mohlo to odejít i ne.
  uncertain,
}

typedef PickedFile = ({String name, File file, int size});

/// Psaní jedné zprávy. Odešle se jen na výslovný pokyn a právě jednou –
/// po výpadku ani po vypršení přihlášení se odeslání samo neopakuje.
class ComposeController extends ChangeNotifier {
  ComposeController({
    required this.path,
    required this._client,
    required this._queue,
    required this._drafts,
    required this.onExpired,
  });

  final String path;
  final EdooClient _client;
  final FetchQueue _queue;
  final DraftStore _drafts;

  /// Přihlášení vypršelo → aplikace ho obnoví.
  final void Function() onExpired;

  ComposePhase phase = ComposePhase.loading;
  ComposeForm? form;
  Set<String> recipients = {};
  String subject = '';
  String text = '';
  final files = <PickedFile>[];

  /// Hláška pro uživatele (proč se neodeslalo, příliš velký soubor…).
  String? message;

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<ComposeForm> _fetch() async => parseCompose(
    await _queue.run(() => _client.getHtml(path), priority: Priority.user),
  );

  Future<void> load() async {
    phase = ComposePhase.loading;
    _notify();
    try {
      final f = form = await _fetch();
      final d = _drafts.load(path);
      final known = {for (final o in f.options) o.id};
      subject = d?.subject ?? f.subject;
      text = d?.text ?? '';
      recipients = (d?.recipients ?? f.preselected).intersection(known);
      phase = ComposePhase.editing;
    } on FormatException {
      phase = ComposePhase.unsupported;
    } catch (e) {
      devLog('compose: $e');
      message = isOfflineError(e)
          ? 'Nelze se připojit'
          : 'Formulář se nepodařilo načíst';
      phase = ComposePhase.unavailable;
    }
    _notify();
  }

  bool get dirty =>
      text.trim().isNotEmpty ||
      recipients.isNotEmpty ||
      subject != (form?.subject ?? '');

  void _changed() {
    message = null;
    if (dirty) {
      _drafts.save(
        path,
        Draft(subject: subject, text: text, recipients: recipients),
      );
    } else {
      _drafts.remove(path);
    }
    _notify();
  }

  void setSubject(String s) {
    if (s == subject) return;
    subject = s;
    _changed();
  }

  void setText(String s) {
    if (s == text) return;
    text = s;
    _changed();
  }

  void setRecipients(Set<String> ids) {
    recipients = {...ids};
    _changed();
  }

  void addFiles(List<PickedFile> picked) {
    message = null;
    final f = form!;
    for (final p in picked) {
      if (p.size > f.maxFileBytes) {
        message =
            '${p.name} je moc velký (nejvýš '
            '${(f.maxFileBytes / 1048576).toStringAsFixed(0)} MB)';
      } else if (files.length >= f.maxFiles) {
        message = 'Přiložit jde nejvýš ${f.maxFiles} souborů';
        break;
      } else {
        files.add(p);
      }
    }
    _notify();
  }

  void removeFile(int i) {
    files.removeAt(i);
    _notify();
  }

  Future<void> discard() async {
    subject = form?.subject ?? '';
    text = '';
    recipients = {};
    files.clear();
    message = null;
    await _drafts.remove(path);
    _notify();
  }

  /// Co ještě chybí; null = jde odeslat.
  String? get problem => form?.fixedRecipient == null && recipients.isEmpty
      ? 'Vyber příjemce'
      : subject.trim().isEmpty
      ? 'Vyplň předmět'
      : text.trim().isEmpty
      ? 'Napiš text zprávy'
      : null;

  /// Jména pro potvrzení před odesláním.
  String get recipientNames => [
    ?form?.fixedRecipient,
    for (final o in form?.options ?? const <Recipient>[])
      if (recipients.contains(o.id)) o.name,
  ].join('; ');

  /// Po nejistém výsledku se uživatel rozhodl pokračovat v psaní.
  void resumeEditing() {
    phase = ComposePhase.editing;
    _notify();
  }

  Future<void> send() async {
    final f = form;
    if (phase != ComposePhase.editing || f == null || problem != null) return;
    phase = ComposePhase.sending;
    message = null;
    _notify();
    try {
      final page = await _client.postMultipart(
        f.action,
        {
          for (final e in f.hidden.entries) e.key: [e.value],
          'recipients[]': [...recipients],
          'subject': [subject.trim()],
          'content': [textToHtml(text, f.quoteHtml)],
        },
        [
          for (final (i, p) in files.indexed)
            (field: 'file${i + 1}', name: p.name, file: p.file),
        ],
      );
      final back = _returned(page);
      if (back == null) {
        await _drafts.remove(path);
        phase = ComposePhase.sent;
      } else {
        // Server formulář odmítl a poslal ho zpátky; má nový token.
        form = ComposeForm(
          action: back.action,
          hidden: back.hidden,
          options: back.options,
          subject: f.subject,
          quoteHtml: f.quoteHtml,
          maxFiles: back.maxFiles,
          maxFileBytes: back.maxFileBytes,
          fixedRecipient: f.fixedRecipient,
        );
        message = [
          'Zpráva se neodeslala.',
          ...back.errors.toSet().take(3),
        ].join(' ');
        phase = ComposePhase.editing;
      }
    } on SessionExpiredException {
      message = 'Přihlášení vypršelo, zpráva se neodeslala. Obnovuji…';
      _notify();
      onExpired();
      try {
        form = await _fetch(); // počká na nové přihlášení
        message = 'Přihlášení je obnovené. Odešli zprávu znovu.';
      } catch (_) {
        message = 'Zpráva se neodeslala, přihlas se a zkus to znovu.';
      }
      phase = ComposePhase.editing;
    } on UncertainResultException catch (e) {
      devLog('compose: $e');
      phase = ComposePhase.uncertain;
    } catch (e) {
      devLog('compose: $e');
      message = isOfflineError(e)
          ? 'Jsi offline, zpráva se neodeslala.'
          : 'Zpráva se neodeslala, zkus to znovu.';
      phase = ComposePhase.editing;
    }
    _notify();
  }

  /// Formulář s naším textem = server ho nepřijal. Prázdný formulář nebo
  /// jiná stránka = odesláno.
  ComposeForm? _returned(String? page) {
    if (page == null) return null;
    final ComposeForm f;
    try {
      f = parseCompose(page);
    } on FormatException {
      return null;
    }
    String plain(String h) => cleanText(html.parseFragment(h).text ?? '');
    return plain(f.quoteHtml).contains(plain(textToHtml(text))) ? f : null;
  }
}
