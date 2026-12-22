import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:html/parser.dart' as html;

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
    this.verifyDelays = const [
      Duration.zero,
      Duration(seconds: 2),
      Duration(seconds: 4),
    ],
  });

  final String path;
  final EdooClient _client;
  final FetchQueue _queue;
  final DraftStore _drafts;

  /// Přihlášení vypršelo → aplikace ho obnoví.
  final void Function() onExpired;

  /// Kdy se po odeslání dívat do Odeslaných.
  final List<Duration> verifyDelays;

  /// Právě odesílané zprávy; nová obrazovka na výsledek počká.
  static final _active = <String, Future<void>>{};

  String get draftKey => '${form?.owner}|$path';

  Draft _draft({bool pending = false}) => Draft(
    subject: subject,
    text: text,
    recipients: recipients,
    pending: pending,
  );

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
    await _active[path];
    try {
      final f = form = await _fetch();
      final d = _drafts.load(draftKey);
      final known = {for (final o in f.options) o.id};
      subject = d?.subject ?? f.subject;
      text = d?.text ?? '';
      recipients = (d?.recipients ?? f.preselected).intersection(known);
      phase = d?.pending ?? false
          ? ComposePhase.uncertain
          : ComposePhase.editing;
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
      _drafts.save(draftKey, _draft());
    } else {
      _drafts.remove(draftKey);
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
    await _drafts.remove(draftKey);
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
    _drafts.save(draftKey, _draft());
    _notify();
  }

  Future<void> send() async {
    if (phase != ComposePhase.editing || form == null || problem != null) {
      return;
    }
    phase = ComposePhase.sending;
    message = null;
    _notify();
    final done = Completer<void>();
    _active[path] = done.future;
    try {
      await _send(form!);
    } finally {
      unawaited(_active.remove(path));
      done.complete();
      _notify();
    }
  }

  /// Jistě neodesláno → zpátky k psaní s vysvětlením.
  Future<void> _notSent(String why) async {
    message = why;
    phase = ComposePhase.editing;
    await _drafts.save(draftKey, _draft());
  }

  Future<void> _send(ComposeForm mine) async {
    // 1. Ještě nic neodesílat: čerstvý formulář (platný token a přihlášení)
    //    a stav Odeslaných, podle kterého se pozná výsledek.
    final int? before;
    try {
      final fresh = parseCompose(await _client.getHtml(path));
      if (fresh.owner != mine.owner) {
        await _notSent('Přihlášený je teď jiný účet, zpráva se neodeslala.');
        return;
      }
      form = fresh;
      before = _inSent(await _client.getHtml(_sentPath));
    } on SessionExpiredException {
      message = 'Přihlášení vypršelo, zpráva se neodeslala. Obnovuji…';
      _notify();
      onExpired();
      try {
        final f = await _fetch(); // počká na nové přihlášení
        if (f.owner == mine.owner) form = f;
        await _notSent('Přihlášení je obnovené. Odešli zprávu znovu.');
      } catch (_) {
        await _notSent('Zpráva se neodeslala, přihlas se a zkus to znovu.');
      }
      return;
    } catch (e) {
      devLog('compose: $e');
      await _notSent(
        isOfflineError(e)
            ? 'Jsi offline, zpráva se neodeslala.'
            : 'Server neodpovídá, zpráva se neodeslala. Zkus to za chvíli.',
      );
      return;
    }

    // 2. Odeslat, právě jednou. Poznámka „nevím“ v konceptu platí, dokud se
    //    neukáže opak – i kdyby se aplikace teď zavřela.
    await _drafts.save(draftKey, _draft(pending: true));
    final f = form!;
    String? page;
    try {
      page = await _client.postMultipart(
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
    } on UncertainResultException catch (e) {
      devLog('compose: $e');
    } on SessionExpiredException {
      onExpired();
      await _notSent(
        'Přihlášení vypršelo, zpráva se neodeslala. Zkus to za chvíli znovu.',
      );
      return;
    } catch (e) {
      devLog('compose: $e');
      await _notSent(
        isOfflineError(e)
            ? 'Jsi offline, zpráva se neodeslala.'
            : 'Zpráva se neodeslala, zkus to znovu.',
      );
      return;
    }

    // 3. Odesláno je, až když je zpráva v Odeslaných.
    final rejection = _rejection(page);
    if (await _appeared(before, once: rejection != null)) {
      await _drafts.remove(draftKey);
      phase = ComposePhase.sent;
    } else if (rejection != null) {
      await _notSent('Zpráva se neodeslala. $rejection'.trim());
    } else {
      phase = ComposePhase.uncertain;
    }
  }

  static const _sentPath = '/overview/sent';

  /// Kolikrát je předmět zprávy v Odeslaných; null = nejde zjistit.
  int? _inSent(String page) {
    String norm(String s) => s.replaceAll(RegExp(r'\s+'), '').toLowerCase();
    final grid = html.parse(page).getElementById('inbox-grid');
    if (grid == null) return null;
    var needle = norm(subject);
    if (needle.length > 40) needle = needle.substring(0, 40);
    return needle.allMatches(norm(grid.text)).length;
  }

  Future<bool> _appeared(int? before, {required bool once}) async {
    if (before == null) return false;
    for (final d in once ? verifyDelays.take(1) : verifyDelays) {
      await Future<void>.delayed(d);
      try {
        final now = _inSent(await _client.getHtml(_sentPath));
        if (now != null && now > before) return true;
      } catch (e) {
        devLog('compose: odeslané $e');
        if (e is SessionExpiredException) {
          onExpired();
          return false;
        }
      }
    }
    return false;
  }

  /// Server vrátil formulář s chybou nebo s naším textem → důvod odmítnutí.
  String? _rejection(String? page) {
    if (page == null) return null;
    final ComposeForm f;
    try {
      f = parseCompose(page);
    } on FormatException {
      return null;
    }
    String plain(String h) =>
        (html.parseFragment(h).text ?? '').replaceAll(RegExp(r'\s+'), '');
    if (f.errors.isNotEmpty) return f.errors.toSet().take(3).join(' ');
    return plain(f.quoteHtml).contains(plain(textToHtml(text))) ? '' : null;
  }
}
