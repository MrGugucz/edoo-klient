enum InboxKind { message, assignment, exam, evaluation, event, other }

/// Jedna položka Schránky.
class InboxItem {
  const InboxItem({
    required this.objectId,
    required this.objectTable,
    required this.kind,
    required this.title,
    required this.typeLabel,
    required this.sender,
    required this.href,
    this.due,
    this.preview = '',
    this.createdAt,
    this.mark,
    this.weight,
    this.replyHref,
    this.unread = false,
    this.starred = false,
    this.needsAction = false,
  });

  /// S [objectTable] určuje položku na serveru (akce archivovat, připnout…).
  final String objectId;
  final String objectTable;
  final InboxKind kind;
  final String title;
  final String typeLabel;
  final String sender;
  final String href;
  final String? due;
  final String preview;
  final DateTime? createdAt;
  final String? mark;
  final double? weight;
  final String? replyHref;
  final bool unread;
  final bool starred;

  /// Web u položky ukazuje „Potvrďte“ apod.; vyřizuje se v detailu.
  final bool needsAction;

  String get key => '$objectTable:$objectId';

  InboxItem copyWith({bool? unread, bool? starred}) => InboxItem(
    objectId: objectId,
    objectTable: objectTable,
    kind: kind,
    title: title,
    typeLabel: typeLabel,
    sender: sender,
    href: href,
    due: due,
    preview: preview,
    createdAt: createdAt,
    mark: mark,
    weight: weight,
    replyHref: replyHref,
    unread: unread ?? this.unread,
    starred: starred ?? this.starred,
    needsAction: needsAction,
  );

  Map<String, Object?> toJson() => {
    'id': objectId,
    'table': objectTable,
    'kind': kind.name,
    'title': title,
    'type': typeLabel,
    'sender': sender,
    'href': href,
    'due': due,
    'preview': preview,
    'at': createdAt?.toIso8601String(),
    'mark': mark,
    'weight': weight,
    'reply': replyHref,
    'unread': unread,
    'starred': starred,
    'action': needsAction,
  };

  factory InboxItem.fromJson(Map<String, Object?> j) => InboxItem(
    objectId: j['id']! as String,
    objectTable: j['table']! as String,
    kind: InboxKind.values.byName(j['kind']! as String),
    title: j['title']! as String,
    typeLabel: j['type']! as String,
    sender: j['sender']! as String,
    href: j['href']! as String,
    due: j['due'] as String?,
    preview: j['preview']! as String,
    createdAt: j['at'] == null ? null : DateTime.parse(j['at']! as String),
    mark: j['mark'] as String?,
    weight: (j['weight'] as num?)?.toDouble(),
    replyHref: j['reply'] as String?,
    unread: j['unread']! as bool,
    starred: j['starred']! as bool,
    needsAction: j['action']! as bool,
  );
}
