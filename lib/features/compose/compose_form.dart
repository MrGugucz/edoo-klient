import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:html/parser.dart' as html;

import '../../core/cz_date.dart';

class Recipient {
  const Recipient(this.id, this.name, this.note);
  final String id;
  final String name;

  /// Co učí, např. „FYZ - 1.X“.
  final String note;
}

/// Formulář zprávy tak, jak ho poslal server (`#frm-messageComposer-form`).
class ComposeForm {
  const ComposeForm({
    required this.action,
    required this.hidden,
    required this.options,
    required this.subject,
    required this.quoteHtml,
    required this.maxFiles,
    required this.maxFileBytes,
    required this.owner,
    this.fixedRecipient,
    this.preselected = const {},
    this.errors = const [],
  });

  /// Otisk přihlášeného účtu; odděluje koncepty různých lidí.
  final String owner;
  final String action;

  /// Skrytá pole včetně jednorázového `token_form` a tlačítka.
  final Map<String, String> hidden;
  final List<Recipient> options;
  final Set<String> preselected;

  /// Příjemce odpovědi (nejde změnit).
  final String? fixedRecipient;
  final String subject;

  /// Obsah předvyplněný serverem: u odpovědi citace původní zprávy.
  final String quoteHtml;
  final int maxFiles;
  final int maxFileBytes;
  final List<String> errors;
}

ComposeForm parseCompose(String source) {
  final doc = html.parse(source);
  final f = doc.getElementById('frm-messageComposer-form');
  if (f == null) {
    throw const FormatException('Stránka neobsahuje formulář zprávy');
  }
  final files = f.querySelectorAll('input[type="file"]');
  final limits = [
    for (final i in files)
      ?int.tryParse(
        RegExp(r'"arg":\s*(\d+)')
                .firstMatch(i.attributes['data-nette-rules'] ?? '')
                ?.group(1) ??
            '',
      ),
  ];
  final fixed = [
    for (final li in f.querySelectorAll('ul.recipients li')) cleanText(li.text),
  ];
  final options = f.querySelectorAll('select[name="recipients[]"] option');
  final identity = RegExp(r'uuIdentity\s*=\s*"([^"]+)"')
      .firstMatch(source)
      ?.group(1);
  return ComposeForm(
    owner: identity == null
        ? ''
        : sha256.convert(utf8.encode(identity)).toString().substring(0, 16),
    action: f.attributes['action'] ?? '',
    hidden: {
      for (final i in f.querySelectorAll(
        'input[type="hidden"], input[type="submit"]',
      ))
        // „on“ = obsah je HTML z editoru (nastavuje ho skript webu).
        ?i.attributes['name']: i.attributes['name'] == 'editorStatus'
            ? 'on'
            : i.attributes['value'] ?? '',
    },
    options: [
      for (final o in options)
        if ((o.attributes['value'] ?? '').isNotEmpty)
          () {
            final t = cleanText(o.text);
            final m = RegExp(r'^(.*?) \((.*)\)$').firstMatch(t);
            return Recipient(o.attributes['value']!, m?[1] ?? t, m?[2] ?? '');
          }(),
    ],
    preselected: {
      for (final o in options)
        if (o.attributes.containsKey('selected')) ?o.attributes['value'],
    },
    fixedRecipient: fixed.isEmpty ? null : fixed.join(', '),
    subject:
        f.querySelector('input[name="subject"]')?.attributes['value'] ?? '',
    quoteHtml: f.querySelector('textarea[name="content"]')?.text ?? '',
    maxFiles: files.length,
    maxFileBytes: limits.isEmpty
        ? 20 * 1024 * 1024
        : limits.reduce((a, b) => a < b ? a : b),
    errors: [
      for (final e in doc.querySelectorAll('.flash, .error, ul.errors li'))
        if (cleanText(e.text).isNotEmpty) cleanText(e.text),
    ],
  );
}
