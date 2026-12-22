import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../ui/edoo_box.dart';
import 'detail_models.dart';
import 'rich_text.dart';

IconData fileIcon(String name) => switch (name.split('.').last.toLowerCase()) {
  'pdf' => Icons.picture_as_pdf_outlined,
  'png' || 'jpg' || 'jpeg' || 'gif' || 'webp' => Icons.image_outlined,
  'doc' || 'docx' || 'odt' || 'txt' || 'rtf' => Icons.description_outlined,
  'xls' || 'xlsx' || 'ods' || 'csv' => Icons.table_chart_outlined,
  'ppt' || 'pptx' || 'odp' => Icons.slideshow_outlined,
  'zip' || 'rar' || '7z' => Icons.folder_zip_outlined,
  _ => Icons.attach_file,
};

/// Detail jako na webu: bílý box, šedé popisky nad hodnotami, pod ním
/// přílohy a odkazy.
class DetailView extends StatelessWidget {
  const DetailView({
    super.key,
    required this.detail,
    required this.onLink,
    required this.onFile,
    required this.onWeb,
    this.onReply,
  });

  final DetailPage detail;
  final void Function(Uri) onLink;
  final void Function(DetailFile) onFile;

  /// Otevřít původní stránku (potvrzení účasti, odevzdání…).
  final VoidCallback onWeb;
  final VoidCallback? onReply;

  @override
  Widget build(BuildContext context) {
    final e = context.edoo;
    Widget label(String s) => Text(
      '$s:',
      style: const TextStyle(fontSize: 15, color: Color(0xFF999999)),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EdooBox(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 16, 12, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (detail.titleLabel.isNotEmpty) label(detail.titleLabel),
                  SelectableText(
                    detail.title,
                    style: const TextStyle(fontSize: 21, height: 1.3),
                  ),
                  const SizedBox(height: 14),
                  for (final r in detail.rows) ...[
                    label(r.label),
                    const SizedBox(height: 2),
                    if (r.html != null)
                      RichHtml(r.html!, onLink: onLink)
                    else if (r.href != null)
                      InkWell(
                        onTap: () => onLink(Uri.parse(r.href!)),
                        child: Text(
                          r.text!,
                          style: TextStyle(fontSize: 15, color: e.accent),
                        ),
                      )
                    else
                      SelectableText(
                        r.text!,
                        style: const TextStyle(fontSize: 15),
                      ),
                    const SizedBox(height: 14),
                  ],
                  if (detail.hasForm)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: FilledButton(
                        onPressed: onWeb,
                        child: const Text('Vyřídit na webu'),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (detail.files.isNotEmpty) ...[
            const SizedBox(height: 18),
            Text.rich(
              TextSpan(
                text: 'Přiložené soubory ',
                children: [
                  TextSpan(
                    text: '(${detail.files.length})',
                    style: TextStyle(color: e.muted),
                  ),
                ],
              ),
              style: const TextStyle(fontSize: 20),
            ),
            const SizedBox(height: 8),
            for (final f in detail.files)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: EdooBox(
                  onTap: () => onFile(f),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Icon(fileIcon(f.name), color: e.accent, size: 28),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                f.name,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                'Otevřít soubor',
                                style: TextStyle(fontSize: 15, color: e.accent),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
          const SizedBox(height: 6),
          Wrap(
            spacing: 24,
            children: [
              if (onReply != null) EdooLink('Odpovědět', onTap: onReply!),
              EdooLink('Zobrazit na webu', onTap: onWeb),
            ],
          ),
        ],
      ),
    );
  }
}
