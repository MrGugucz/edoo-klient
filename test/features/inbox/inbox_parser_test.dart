import 'dart:convert';

import 'package:edoo_klient/core/cz_date.dart';
import 'package:edoo_klient/features/inbox/inbox_models.dart';
import 'package:edoo_klient/features/inbox/inbox_parser.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures.dart';

void main() {
  late List<InboxItem> items;
  setUpAll(() => items = parseInbox(fixture('synthetic/inbox.html')));
  InboxItem byId(String id) => items.singleWhere((i) => i.objectId == id);

  test('jen skutečné položky, ne nápověda ani oznámení o archivaci', () {
    expect(items.map((i) => i.objectId), [
      '101',
      '202',
      '303',
      '404',
      '505',
      '606',
    ]);
    expect(items.map((i) => i.kind), [
      InboxKind.message,
      InboxKind.exam,
      InboxKind.assignment,
      InboxKind.evaluation,
      InboxKind.event,
      InboxKind.other,
    ]);
  });

  test('zpráva: všechny údaje', () {
    final m = byId('101');
    expect(m.title, 'Výlet do hor');
    expect(m.typeLabel, 'Zpráva');
    expect(m.sender, 'Mgr. Alena Vzorová');
    expect(m.preview, 'Dobrý den, posílám informace k výletu.');
    expect(m.createdAt, DateTime(2026, 11, 23, 10, 17));
    expect(m.href, '/messages/detail?message=101');
    expect(
      m.replyHref,
      '/messages/reply?kind=datatemplate.message&oid=101&noFollowers=1',
    );
    expect(m.unread, isTrue);
    expect(m.starred, isFalse);
    expect(m.key, 'datatemplate.message:101');
  });

  test('písemka má termín, je připnutá a patří do tabulky úkolů', () {
    final e = byId('202');
    expect(e.due, '5. 1. 2027, od 12:15 do 13:00');
    expect(e.objectTable, 'datatemplate.assignment');
    expect(e.starred, isTrue);
    expect(e.unread, isFalse);
  });

  test('známka, potvrzení, „Dnes“ a datum bez času', () {
    expect(byId('404').mark, '2+');
    expect(byId('404').weight, 0.4);
    expect(byId('303').needsAction, isTrue);
    expect(byId('303').createdAt, DateTime(2026, 12, 22, 8, 5));
    expect(byId('606').createdAt, DateTime(2026, 9, 1));
  });

  test('prázdná schránka → [], jiná stránka → FormatException', () {
    expect(parseInbox('<div id="inbox-grid"></div>'), isEmpty);
    expect(() => parseInbox('<p>něco jiného</p>'), throwsFormatException);
  });

  test('JSON tam a zpět', () {
    final back = [
      for (final i in items)
        InboxItem.fromJson(
          (jsonDecode(jsonEncode(i.toJson())) as Map).cast<String, Object?>(),
        ),
    ];
    expect(back.map((i) => i.toJson()), items.map((i) => i.toJson()));
  });

  test('české datum', () {
    expect(
      parseCzDate('Po 23. 11. 2026, 10:17'),
      DateTime(2026, 11, 23, 10, 17),
    );
    expect(parseCzDate('1. 9. 2026'), DateTime(2026, 9, 1));
    expect(parseCzDate('neomezeno'), isNull);
  });
}
