import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/error_report.dart';
import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../update/update_banner.dart';
import 'login_webview.dart';

/// „HTTPS://Skola.Edookit.net/timetable“ → „skola.edookit.net“
String normalizeHost(String v) => v
    .trim()
    .toLowerCase()
    .replaceFirst(RegExp(r'^https?://'), '')
    .replaceFirst(RegExp(r'/.*$'), '');

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  late final _host = TextEditingController(
    text: ref.read(settingsProvider).schoolHost,
  );
  String? _error;
  bool _busy = false;

  Future<void> _login() async {
    final host = normalizeHost(_host.text);
    if (!host.contains('.')) {
      setState(() => _error = 'Zadej adresu školy, např. sos-nmor.edookit.net');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final settings = ref.read(settingsProvider.notifier);
    await settings.update(
      ref.read(settingsProvider).copyWith(schoolHost: host),
    );
    if (!mounted) return;
    final ok = await showLoginWebView(
      context,
      host: host,
      vault: ref.read(cookieVaultProvider),
    );
    // Mohl se přihlásit někdo jiný → data předchozího účtu pryč.
    if (ok) await ref.read(localDataProvider).clear();
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      ref.read(authProvider.notifier).set(AuthState.loggedIn);
    } else {
      setState(() => _error = 'Přihlášení se nepodařilo dokončit.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      bottomNavigationBar: const SafeArea(child: UpdateBanner()),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Edoo Klient',
                  textAlign: TextAlign.center,
                  style: t.textTheme.headlineMedium?.copyWith(
                    color: context.edoo.accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Rychlý klient pro Edookit',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: context.edoo.muted),
                ),
                const SizedBox(height: 32),
                TextField(
                  controller: _host,
                  decoration: const InputDecoration(
                    labelText: 'Adresa školy',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.url,
                  onSubmitted: (_) => _login(),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _busy ? null : _login,
                  icon: const Icon(Icons.login),
                  label: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('Přihlásit přes Plus4U'),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: t.colorScheme.error),
                  ),
                ],
                const SizedBox(height: 24),
                Text(
                  'Heslo ani 2FA kód aplikace nevidí – přihlašuješ se přímo u Plus4U.',
                  textAlign: TextAlign.center,
                  style: t.textTheme.bodySmall?.copyWith(
                    color: context.edoo.muted,
                  ),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => showErrorLogDialog(context),
                  child: Text(
                    'Záznam chyb',
                    style: TextStyle(color: context.edoo.muted, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
