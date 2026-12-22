import 'package:material_ui/material_ui.dart';

import '../core/sync/cached_resource.dart';
import '../core/theme.dart';

/// Ikona a text místo obsahu (prázdný týden, chyba…), volitelně tlačítko.
/// Je to seznam, aby na něm fungovalo stažení dolů pro obnovení.
class StatusMessage extends StatelessWidget {
  const StatusMessage({
    super.key,
    required this.icon,
    required this.text,
    this.onRetry,
    this.retryLabel = 'Zkusit znovu',
  });

  final IconData icon;
  final String text;
  final VoidCallback? onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) => ListView(
    physics: const AlwaysScrollableScrollPhysics(),
    children: [
      const SizedBox(height: 80),
      Icon(icon, size: 40, color: context.edoo.muted),
      const SizedBox(height: 12),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16, color: context.edoo.muted),
        ),
      ),
      if (onRetry != null)
        Center(
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: FilledButton.tonal(
              onPressed: onRetry,
              child: Text(retryLabel),
            ),
          ),
        ),
    ],
  );
}

/// Data nejsou ani v paměti a stažení se nepovedlo.
class LoadFailed extends StatelessWidget {
  const LoadFailed({
    super.key,
    required this.state,
    required this.errorText,
    required this.onRetry,
  });

  final ResourceState<Object?> state;
  final String errorText;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => StatusMessage(
    icon: Icons.cloud_off,
    text: state.offline ? 'Nelze se připojit' : errorText,
    onRetry: onRetry,
  );
}
