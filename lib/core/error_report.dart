import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../dev/dev_dump.dart';

File? _logFile;

/// Soubor se záznamem chyb (i v release buildu), nebo null před instalací.
File? get errorLogFile => _logFile;

void _write(String kind, Object error, StackTrace? stack) {
  final msg =
      '${DateTime.now().toIso8601String()} [$kind] $error\n'
      '${stack == null ? '' : stack.toString().split('\n').take(25).join('\n')}\n\n';
  devLog('CHYBA [$kind] $error');
  final f = _logFile;
  if (f == null) return;
  try {
    if (f.existsSync() && f.lengthSync() > 200 * 1024) {
      final t = f.readAsStringSync();
      f.writeAsStringSync(t.substring(t.length - 100 * 1024));
    }
    f.writeAsStringSync(msg, mode: FileMode.append);
  } catch (_) {}
}

Future<String> readErrorLog() async {
  final f = _logFile;
  if (f == null || !await f.exists()) return '';
  return f.readAsString();
}

Future<void> clearErrorLog() async {
  final f = _logFile;
  if (f != null && await f.exists()) await f.delete();
}

/// Zachytí chyby Flutteru i asynchronní chyby, zapíše je do souboru
/// a místo šedé plochy (release) ukáže čitelné hlášení.
void installErrorReporting(Directory supportDir) {
  _logFile = File('${supportDir.path}/errors.log');
  final previous = FlutterError.onError;
  FlutterError.onError = (d) {
    _write('flutter', d.exception, d.stack);
    previous?.call(d);
  };
  PlatformDispatcher.instance.onError = (e, st) {
    _write('async', e, st);
    return true;
  };
  ErrorWidget.builder = (d) => _ErrorPanel(d);
}

/// Dialog se záznamem chyb (posledních ~6000 znaků) a tlačítkem Kopírovat.
Future<void> showErrorLogDialog(BuildContext context) async {
  final all = await readErrorLog();
  final text = all.isEmpty
      ? 'Žádné chyby.'
      : all.length > 6000
      ? '…${all.substring(all.length - 6000)}'
      : all;
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Záznam chyb'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: SelectableText(text, style: const TextStyle(fontSize: 12)),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await clearErrorLog();
            if (c.mounted) Navigator.of(c).pop();
          },
          child: const Text('Smazat'),
        ),
        TextButton(
          onPressed: () => Clipboard.setData(ClipboardData(text: all)),
          child: const Text('Kopírovat'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(c).pop(),
          child: const Text('Zavřít'),
        ),
      ],
    ),
  );
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel(this.d);
  final FlutterErrorDetails d;

  @override
  Widget build(BuildContext context) {
    final stack = (d.stack?.toString() ?? '').split('\n').take(6).join('\n');
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: const Color(0xFF2A1F1F),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: ListView(
            children: [
              const Text(
                'Něco se pokazilo',
                style: TextStyle(
                  color: Color(0xFFFFB4A8),
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${d.exception}',
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
              const SizedBox(height: 6),
              Text(
                stack,
                style: const TextStyle(color: Color(0xFFBBBBBB), fontSize: 11),
              ),
              const SizedBox(height: 8),
              const Text(
                'Chyba je uložená: Více → Nastavení aplikace → Záznam chyb.',
                style: TextStyle(color: Color(0xFFBBBBBB), fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
