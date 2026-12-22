/// Edookit (Nette) provádí akce i přes obyčejný odkaz s parametrem `do=`.
bool hasAction(Uri u) =>
    u.queryParameters.keys.any((k) => k == 'do' || k.endsWith('-do'));

/// Smí se stránka načíst znovu bez uživatele? Jen obyčejné zobrazení na
/// serveru školy. Edookit (Nette) provádí akce i přes odkaz s parametrem
/// `do=` (archivace, označení…), a formuláře přes POST – ty se nikdy
/// samy neopakují.
bool isRepeatable(Uri? u, {String? method, required String host}) =>
    u != null &&
    u.isScheme('https') &&
    u.host == host &&
    (method == null || method.toUpperCase() == 'GET') &&
    !hasAction(u) &&
    !u.path.startsWith('/user/logout');

/// Název souboru ze serveru bez cest a zakázaných znaků.
String safeFileName(String? name) {
  var n = (name ?? '')
      .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '_')
      .replaceFirst(RegExp(r'^[.\s]+'), '')
      .trim();
  if (n.isEmpty) return 'soubor';
  const max = 120;
  if (n.length > max) {
    final dot = n.lastIndexOf('.');
    final ext = dot > 0 && n.length - dot <= 10 ? n.substring(dot) : '';
    n = n.substring(0, max - ext.length) + ext;
  }
  return n;
}
