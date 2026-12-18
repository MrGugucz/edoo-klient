import 'package:edoo_klient/features/login/login_detector.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures.dart';

void main() {
  test('přihlášená stránka obsahuje odkaz na odhlášení', () {
    expect(isLoggedInPage(loggedInStub), isTrue);
  });

  test('přihlašovací stránka není přihlášená, i když obsahuje oidc-logout', () {
    expect(isLoggedInPage(fixture('login_page.html')), isFalse);
  });

  test('přesměrování na Plus4U je přihlašovací redirect', () {
    expect(
      isLoginRedirect(
        Uri.parse('https://uuidentity.plus4u.net/uu-oidc-maing02/x/oidc/auth'),
        'skola.edookit.net',
        '',
      ),
      isTrue,
    );
  });

  test('cesta /user/login je přihlašovací redirect', () {
    expect(
      isLoginRedirect(
        Uri.parse('https://skola.edookit.net/user/login'),
        'skola.edookit.net',
        loggedInStub,
      ),
      isTrue,
    );
  });

  test('běžná přihlášená stránka školy není redirect', () {
    expect(
      isLoginRedirect(
        Uri.parse('https://skola.edookit.net/timetable/'),
        'skola.edookit.net',
        loggedInStub,
      ),
      isFalse,
    );
  });
}
