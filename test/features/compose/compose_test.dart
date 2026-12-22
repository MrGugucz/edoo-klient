import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:edoo_klient/core/providers.dart';
import 'package:edoo_klient/core/session/edoo_client.dart';
import 'package:edoo_klient/core/settings.dart';
import 'package:edoo_klient/core/sync/fetch_queue.dart';
import 'package:edoo_klient/core/theme.dart';
import 'package:edoo_klient/features/compose/compose_controller.dart';
import 'package:edoo_klient/features/compose/compose_form.dart';
import 'package:edoo_klient/features/compose/compose_screen.dart';
import 'package:edoo_klient/features/compose/draft_store.dart';
import 'package:edoo_klient/features/compose/markup.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_adapter.dart';
import '../../support/fixtures.dart';
import '../../support/memory_vault.dart';

const _reply = '/messages/reply?kind=datatemplate.message&oid=101';

void main() {
  group('formulář', () {
    test('nová zpráva', () {
      final f = parseCompose(fixture('synthetic/compose_new.html'));
      expect(f.action, '/messages/new');
      expect(f.hidden, {
        '_submit': 'Odeslat',
        'token_form': 'token-1',
        'editorStatus': 'on',
        '_do': 'messageComposer-form-submit',
      });
      expect(f.options.map((r) => r.id), ['5', '6', '7']);
      expect(f.options[1].name, 'Smyšlený Bohuslav, Ing.');
      expect(f.options[1].note, 'FYZ - 1.X, FYZ 1 - 1.X');
      expect(f.options[2].note, '');
      expect(f.fixedRecipient, isNull);
      expect(f.maxFiles, 2);
      expect(f.maxFileBytes, 1000);
    });

    test('odpověď: pevný příjemce, předmět a citace', () {
      final f = parseCompose(fixture('synthetic/compose_reply.html'));
      expect(f.action, contains('oid=101'));
      expect(f.fixedRecipient, 'Alena Vzorová');
      expect(f.subject, 'RE: Výlet do hor');
      expect(f.quoteHtml, startsWith('<br><br>-----'));
      expect(() => parseCompose('<p>x</p>'), throwsFormatException);
    });
  });

  group('formátování', () {
    test('odstavce a nic z textu neprojde jako HTML', () {
      expect(
        textToHtml('a <b> & "c"\n\nd'),
        '<p>a &lt;b&gt; &amp; &quot;c&quot;</p><p><br></p><p>d</p>',
      );
    });

    test('tučné, kurzíva, podtržení a seznamy', () {
      expect(
        textToHtml('**Pozor** na *termín* a __místo__'),
        '<p><strong>Pozor</strong> na <em>termín</em> a <u>místo</u></p>',
      );
      expect(
        textToHtml('Vzít:\n- boty\n- čaj\n1. ráno\n2. večer\nDíky'),
        '<p>Vzít:</p><ul><li>boty</li><li>čaj</li></ul>'
        '<ol><li>ráno</li><li>večer</li></ol><p>Díky</p>',
      );
    });

    test('obyčejné hvězdičky a podtržítka zůstanou', () {
      expect(textToHtml('5*3*2 a muj_soubor__x.txt'), contains('5*3*2'));
      expect(textToHtml('muj__soubor__x'), '<p>muj__soubor__x</p>');
      expect(textToHtml('** nic **'), '<p>** nic **</p>');
    });

    test('tlačítka: obalit výběr, znovu odebrat, seznam', () {
      const v = TextEditingValue(
        text: 'ahoj světe',
        selection: TextSelection(baseOffset: 5, extentOffset: 10),
      );
      final b = toggleWrap(v, '**');
      expect(b.text, 'ahoj **světe**');
      expect(toggleWrap(b, '**').text, 'ahoj světe');
      final l = toggleList(
        const TextEditingValue(
          text: 'a\nb',
          selection: TextSelection(baseOffset: 0, extentOffset: 3),
        ),
        ordered: true,
      );
      expect(l.text, '1. a\n2. b');
      expect(toggleList(l, ordered: true).text, 'a\nb');
    });
  });

  group('odeslání', () {
    late FakeAdapter adapter;
    late DraftStore drafts;
    late FetchQueue queue;
    late int expired;
    late List<String> sent;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      drafts = DraftStore(await SharedPreferences.getInstance());
      expired = 0;
      sent = ['Starší zpráva'];
      queue = FetchQueue(onSessionExpired: () => expired++);
      adapter = FakeAdapter()
        ..on(
          'GET',
          '/messages/new',
          (_) => FakeReply(200, fixture('synthetic/compose_new.html')),
        )
        ..on(
          'GET',
          _reply,
          (_) => FakeReply(200, fixture('synthetic/compose_reply.html')),
        )
        ..on(
          'GET',
          '/overview/sent',
          (_) => FakeReply(
            200,
            '$loggedInStub<div id="inbox-grid">'
            '${sent.map((s) => '<div class="item">$s</div>').join()}</div>',
          ),
        );
    });

    ComposeController make([String path = '/messages/new']) =>
        ComposeController(
          path: path,
          client: EdooClient(
            host: 'skola.edookit.net',
            vault: MemoryCookieVault(),
            dio: Dio()..httpClientAdapter = adapter,
            retryDelays: const [],
          ),
          queue: queue,
          drafts: drafts,
          onExpired: () => expired++,
          verifyDelays: const [Duration.zero, Duration.zero],
        );

    Future<ComposeController> filled() async {
      final c = make();
      await c.load();
      c
        ..setRecipients({'5', '7'})
        ..setSubject('Dotaz')
        ..setText('Dobrý **den**');
      return c;
    }

    FakeReply redirect(String to) => FakeReply(
      302,
      '',
      headers: {
        'location': [to],
      },
    );
    FakeReply accept(RequestOptions _) {
      sent.insert(0, 'Dotaz');
      return redirect('/overview/sent');
    }

    int posts() => adapter.log.where((o) => o.method == 'POST').length;
    FormData posted() =>
        adapter.log.singleWhere((o) => o.method == 'POST').data as FormData;

    test('pošle všechna pole právě jednou a smaže koncept', () async {
      adapter.on('POST', '/messages/new', accept);
      final c = await filled();
      expect(drafts.load(c.draftKey)!.subject, 'Dotaz');
      await Future.wait([c.send(), c.send()]);
      expect(c.phase, ComposePhase.sent);
      expect(posts(), 1);
      expect(posted().fields.map((e) => '${e.key}=${e.value}').toSet(), {
        '_submit=Odeslat',
        'token_form=token-1',
        'editorStatus=on',
        '_do=messageComposer-form-submit',
        'recipients[]=5',
        'recipients[]=7',
        'subject=Dotaz',
        'content=<p>Dobrý <strong>den</strong></p>',
      });
      expect(drafts.load(c.draftKey), isNull);
    });

    test('odpověď přiloží citaci a nepotřebuje příjemce', () async {
      final f = parseCompose(fixture('synthetic/compose_reply.html'));
      adapter.on('POST', f.action, (_) {
        sent.insert(0, 'RE: Výlet do hor');
        return redirect('/overview/sent');
      });
      final c = make(_reply);
      await c.load();
      expect(c.subject, 'RE: Výlet do hor');
      expect(c.problem, 'Napiš text zprávy');
      c.setText('Děkuji');
      expect(c.problem, isNull);
      await c.send();
      expect(c.phase, ComposePhase.sent);
      final content = posted().fields
          .singleWhere((e) => e.key == 'content')
          .value;
      expect(content, startsWith('<p>Děkuji</p><br><br>-----'));
    });

    test('neúplná zpráva se neodešle', () async {
      final c = make();
      await c.load();
      expect(c.problem, 'Vyber příjemce');
      c.setRecipients({'5'});
      expect(c.problem, 'Vyplň předmět');
      c.setSubject('x');
      expect(c.problem, 'Napiš text zprávy');
      await c.send();
      expect(posts(), 0);
    });

    test('„odesláno“ jen když je zpráva v Odeslaných', () async {
      adapter.on('POST', '/messages/new', (_) => redirect('/overview/sent'));
      final c = await filled();
      await c.send();
      expect(c.phase, ComposePhase.uncertain);
      expect(drafts.load(c.draftKey)!.text, 'Dobrý **den**');
    });

    /// Přesně to, co dio hlásí, když server spojení zavře po odeslání.
    Never drop(RequestOptions o) => throw DioException.connectionError(
      requestOptions: o,
      reason: 'closed',
      error: const HttpException(
        'Connection closed before full header was received',
      ),
    );

    test('výpadek: nevíme → nic neopakovat, text zůstane', () async {
      adapter.on('POST', '/messages/new', drop);
      final c = await filled();
      await c.send();
      expect(c.phase, ComposePhase.uncertain);
      await c.send();
      expect(posts(), 1);
      expect(c.text, 'Dobrý **den**');

      // Nejistota přežije i zavření obrazovky nebo aplikace.
      final again = make();
      await again.load();
      expect(again.phase, ComposePhase.uncertain);
      await again.send();
      expect(posts(), 1);
      again.resumeEditing();
      expect(again.phase, ComposePhase.editing);
      final third = make();
      await third.load();
      expect(third.phase, ComposePhase.editing);
    });

    test('výpadek, ale zpráva v Odeslaných je → odesláno', () async {
      adapter.on('POST', '/messages/new', (o) {
        sent.insert(0, 'Dotaz');
        drop(o);
      });
      final c = await filled();
      await c.send();
      expect(c.phase, ComposePhase.sent);
      expect(posts(), 1);
    });

    test('offline: jistě neodešlo, dá se zkusit znovu', () async {
      final c = await filled();
      adapter.on(
        'GET',
        '/messages/new',
        (_) => throw const SocketException('Failed host lookup'),
      );
      await c.send();
      expect(posts(), 0);
      expect(c.phase, ComposePhase.editing);
      expect(c.message, contains('neodeslala'));
    });

    test('vypršení: nový token, text zůstane, samo neodešle', () async {
      final c = await filled();
      var logged = false;
      adapter.on(
        'GET',
        '/messages/new',
        (_) => logged
            ? FakeReply(
                200,
                fixture('synthetic/compose_new.html')
                    .replaceFirst('token-1', 'token-2'),
              )
            : redirect('/user/login'),
      );
      adapter.on('GET', '/user/login', (_) => FakeReply(200, 'login'));
      final sending = c.send();
      await pumpEventQueue();
      expect(expired, greaterThan(0));
      logged = true; // aplikace mezitím obnovila přihlášení
      queue.resume();
      await sending;
      expect(posts(), 0);
      expect(c.phase, ComposePhase.editing);
      expect(c.form!.hidden['token_form'], 'token-2');
      expect(c.text, 'Dobrý **den**');
      expect(c.recipients, {'5', '7'});
    });

    test('mezitím se přihlásil někdo jiný → neodešle', () async {
      final c = await filled();
      adapter.on(
        'GET',
        '/messages/new',
        (_) => FakeReply(
          200,
          fixture('synthetic/compose_new.html').replaceFirst('"1-1"', '"2-2"'),
        ),
      );
      await c.send();
      expect(posts(), 0);
      expect(c.message, contains('jiný účet'));
      // A jeho nová zpráva nezačne cizím textem.
      final other = make();
      await other.load();
      expect(other.text, '');
    });

    test('server vrátí formulář s chybou → neodesláno', () async {
      final back = fixture('synthetic/compose_new.html').replaceFirst(
        '<textarea name="content" required></textarea>',
        '<div class="flash error">Příjemce neexistuje</div>'
            '<textarea name="content"></textarea>',
      );
      adapter.on('POST', '/messages/new', (_) => FakeReply(200, back));
      final c = await filled();
      await c.send();
      expect(c.phase, ComposePhase.editing);
      expect(c.message, contains('Příjemce neexistuje'));
    });

    test('návrat během odesílání: nová obrazovka počká na výsledek', () async {
      final gate = Completer<void>();
      final slow = _SlowClient(adapter, gate);
      adapter.on('POST', '/messages/new', accept);
      final c = ComposeController(
        path: '/messages/new',
        client: slow,
        queue: queue,
        drafts: drafts,
        onExpired: () {},
        verifyDelays: const [Duration.zero],
      );
      await c.load();
      c
        ..setRecipients({'5'})
        ..setSubject('Dotaz')
        ..setText('x');
      final sending = c.send();
      await pumpEventQueue();
      final again = make();
      final loading = again.load();
      await pumpEventQueue();
      expect(again.phase, ComposePhase.loading);
      gate.complete();
      await Future.wait([sending, loading]);
      expect(c.phase, ComposePhase.sent);
      expect(again.text, '');
      expect(posts(), 1);
    });

    test('přílohy: moc velká a moc souborů', () async {
      final dir = Directory.systemTemp.createTempSync('att');
      final f = File('${dir.path}/a.txt')..writeAsStringSync('x');
      final c = await filled();
      c.addFiles([(name: 'velky.pdf', file: f, size: 1001)]);
      expect(c.files, isEmpty);
      expect(c.message, contains('velky.pdf'));
      c.addFiles([
        for (var i = 0; i < 3; i++) (name: '$i.txt', file: f, size: 1),
      ]);
      expect(c.files, hasLength(2));
      expect(c.message, contains('nejvýš 2'));
    });

    test('koncept se po návratu obnoví', () async {
      await filled();
      final c = make();
      await c.load();
      expect(c.subject, 'Dotaz');
      expect(c.recipients, {'5', '7'});
      await drafts.clear();
      expect(drafts.load(c.draftKey), isNull);
    });

    testWidgets('obrazovka na telefonu: vyplnit a potvrdit', (t) async {
      adapter.on('POST', '/messages/new', accept);
      final prefs = await SharedPreferences.getInstance();
      final c = make();
      await t.runAsync(c.load);
      t.view.physicalSize = const Size(375, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            cacheDirProvider.overrideWithValue(Directory.systemTemp),
          ],
          child: MaterialApp(
            theme: buildTheme(Brightness.dark),
            home: ComposeScreen(path: '/messages/new', controller: c),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);

      await t.tap(find.byKey(const Key('recipients')));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).last, 'vzorova');
      await t.pumpAndSettle();
      await t.tap(find.text('Vzorová Alena, Mgr.'));
      await t.pumpAndSettle();
      await t.tap(find.text('Hotovo'));
      await t.pumpAndSettle();
      expect(c.recipients, {'7'});

      await t.enterText(find.byKey(const Key('subject')), 'Dotaz');
      await t.enterText(find.byKey(const Key('content')), 'Dobrý den');
      await t.pumpAndSettle();
      await t.ensureVisible(find.byKey(const Key('send')));
      await t.tap(find.byKey(const Key('send')));
      await t.pumpAndSettle();
      expect(find.text('Odeslat zprávu?'), findsOne);
      expect(posts(), 0);
      await t.tap(find.text('Zrušit'));
      await t.pumpAndSettle();
      expect(posts(), 0);
      expect(t.takeException(), isNull);
    });
  });
}

/// POST čeká na [gate].
class _SlowClient extends EdooClient {
  _SlowClient(FakeAdapter a, this.gate)
    : super(
        host: 'skola.edookit.net',
        vault: MemoryCookieVault(),
        dio: Dio()..httpClientAdapter = a,
        retryDelays: const [],
      );
  final Completer<void> gate;

  @override
  Future<String?> postMultipart(
    String action,
    Map<String, List<String>> fields,
    List<({String field, String name, File file})> files,
  ) async {
    await gate.future;
    return super.postMultipart(action, fields, files);
  }
}
