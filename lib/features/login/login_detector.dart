/// Přihlášená stránka Edookitu má v menu odkaz na odhlášení.
/// Pozor: přihlašovací stránka obsahuje `oidc-logout-callback`, proto se
/// hledá přesně atribut odkazu.
bool isLoggedInPage(String html) => html.contains('href="/user/logout"');

/// Odpověď znamená, že session vypršela a server chce přihlášení.
bool isLoginRedirect(Uri finalUrl, String schoolHost, String html) {
  if (finalUrl.host.isNotEmpty && finalUrl.host != schoolHost) return true;
  if (finalUrl.path.startsWith('/user/login')) return true;
  return !isLoggedInPage(html);
}
