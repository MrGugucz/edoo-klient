/// Řádek „popisek – hodnota“; hodnota je text, nebo formátované HTML.
class DetailRow {
  const DetailRow(this.label, {this.text, this.html, this.href});
  final String label;
  final String? text;
  final String? html;

  /// Odkaz v hodnotě (např. na předmět).
  final String? href;
}

class DetailFile {
  const DetailFile(this.name, this.href);
  final String name;
  final String href;
}

/// Detail zprávy, akce, písemky, úkolu nebo známky – web je staví stejně.
class DetailPage {
  const DetailPage({
    required this.heading,
    required this.title,
    required this.rows,
    this.titleLabel = '',
    this.files = const [],
    this.replyHref,
    this.hasForm = false,
  });

  final String heading;
  final String title;

  /// Jak se název na stránce jmenuje („Předmět“, „Název události“).
  final String titleLabel;
  final List<DetailRow> rows;
  final List<DetailFile> files;
  final String? replyHref;

  /// Stránka chce potvrzení nebo odevzdání – to se vyřizuje na webu.
  final bool hasForm;

  Map<String, Object?> toJson() => {
    'heading': heading,
    'title': title,
    'titleLabel': titleLabel,
    'rows': [
      for (final r in rows)
        {'l': r.label, 't': r.text, 'h': r.html, 'u': r.href},
    ],
    'files': [
      for (final f in files) {'n': f.name, 'u': f.href},
    ],
    'reply': replyHref,
    'form': hasForm,
  };

  factory DetailPage.fromJson(Map<String, Object?> j) => DetailPage(
    heading: j['heading']! as String,
    title: j['title']! as String,
    titleLabel: j['titleLabel']! as String,
    rows: [
      for (final r in (j['rows']! as List).cast<Map>())
        DetailRow(
          r['l'] as String,
          text: r['t'] as String?,
          html: r['h'] as String?,
          href: r['u'] as String?,
        ),
    ],
    files: [
      for (final f in (j['files']! as List).cast<Map>())
        DetailFile(f['n'] as String, f['u'] as String),
    ],
    replyHref: j['reply'] as String?,
    hasForm: j['form']! as bool,
  );
}
