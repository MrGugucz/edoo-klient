import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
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

/// Obsah detailu: název, formátovaný text, údaje a přílohy.
class DetailView extends StatelessWidget {
  const DetailView({
    super.key,
    required this.detail,
    required this.onLink,
    required this.onFile,
    required this.onWeb,
  });

  final DetailPage detail;
  final void Function(Uri) onLink;
  final void Function(DetailFile) onFile;

  /// Otevřít původní stránku (potvrzení účasti, odevzdání…).
  final VoidCallback onWeb;

  @override
  Widget build(BuildContext context) {
    final e = context.edoo;
    final rich = detail.rows.where((r) => r.html != null);
    final plain = detail.rows.where((r) => r.html == null);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableText(
            detail.title,
            style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          for (final r in rich) RichHtml(r.html!, onLink: onLink),
          if (detail.hasForm)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: FilledButton.icon(
                onPressed: onWeb,
                icon: const Icon(Icons.task_alt),
                label: const Text('Vyřídit na webu'),
              ),
            ),
          if (detail.files.isNotEmpty) ...[
            for (final f in detail.files)
              Card(
                margin: const EdgeInsets.symmetric(vertical: 4),
                child: ListTile(
                  leading: Icon(fileIcon(f.name), color: e.accent),
                  title: Text(f.name),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () => onFile(f),
                ),
              ),
            const SizedBox(height: 8),
          ],
          if (rich.isNotEmpty || detail.files.isNotEmpty) const Divider(),
          for (final r in plain)
            InkWell(
              onTap: r.href == null ? null : () => onLink(Uri.parse(r.href!)),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 116,
                      child: Text(r.label, style: TextStyle(color: e.muted)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        r.text!,
                        style: r.href == null
                            ? null
                            : TextStyle(color: e.accent),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
