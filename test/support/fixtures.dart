import 'dart:io';

/// Načte anonymizovaný HTML vzorek z test/fixtures.
String fixture(String name) => File('test/fixtures/$name').readAsStringSync();

/// Minimální přihlášená stránka (do doby, než bude k dispozici dashboard fixture).
const loggedInStub =
    '<html><body><nav><a href="/user/logout">Odhlásit se</a></nav></body></html>';
