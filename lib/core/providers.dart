import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../dev/dev_dump.dart';
import 'session/cookie_vault.dart';
import 'session/edoo_client.dart';
import 'settings.dart';
import 'sync/cache_store.dart';
import 'sync/fetch_queue.dart';

final cookieVaultProvider = Provider<CookieVault>((ref) => SecureCookieVault());

/// Přepisuje se v main() složkou z path_provider.
final cacheDirProvider = Provider<Directory>(
  (ref) => throw UnimplementedError('cacheDirProvider není přepsán'),
);

final cacheStoreProvider = Provider<CacheStore>(
  (ref) => CacheStore(ref.watch(cacheDirProvider)),
);

/// Aktuální čas; v testech nahrazený.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Dnešní datum. Aplikace může zůstat otevřená přes noc i přes víkend,
/// proto se obnovuje při návratu a každou minutu (viz EdooApp).
class TodayNotifier extends Notifier<DateTime> {
  DateTime _date() {
    final n = ref.read(clockProvider)();
    return DateTime(n.year, n.month, n.day);
  }

  @override
  DateTime build() => _date();

  void refresh() {
    final d = _date();
    if (d != state) state = d;
  }
}

final todayProvider = NotifierProvider<TodayNotifier, DateTime>(
  TodayNotifier.new,
);

/// Stažená data (disk i paměť).
class LocalData {
  LocalData(this._ref);
  final Ref _ref;

  Future<void> clear() async {
    _ref.read(fetchQueueProvider).clear();
    // Zavřená cache ignoruje zápisy požadavků, které ještě dobíhají.
    await _ref.read(cacheStoreProvider).close();
    // Všechny zdroje dat závisí na CacheStore → vytvoří se znovu, prázdné.
    _ref.invalidate(cacheStoreProvider);
  }
}

final localDataProvider = Provider<LocalData>(LocalData.new);

class SessionExpiredNotifier extends Notifier<bool> {
  @override
  bool build() => false;
  void set(bool v) => state = v;
}

final sessionExpiredProvider = NotifierProvider<SessionExpiredNotifier, bool>(
  SessionExpiredNotifier.new,
);

final fetchQueueProvider = Provider<FetchQueue>(
  (ref) => FetchQueue(
    onSessionExpired: () => ref.read(sessionExpiredProvider.notifier).set(true),
  ),
);

final edooClientProvider = Provider<EdooClient>(
  (ref) => EdooClient(
    host: ref.watch(settingsProvider.select((s) => s.schoolHost)),
    vault: ref.watch(cookieVaultProvider),
  ),
);

/// Zvýší se, když má smysl znovu načíst webové stránky, které skončily na
/// přihlášení nebo chybě (obnovené přihlášení, síť, návrat do aplikace).
class PageRefreshNotifier extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final pageRefreshProvider = NotifierProvider<PageRefreshNotifier, int>(
  PageRefreshNotifier.new,
);

enum AuthState { unknown, loggedOut, loggedIn, loggingOut }

class AuthNotifier extends Notifier<AuthState> {
  @override
  AuthState build() {
    _check();
    return AuthState.unknown;
  }

  Future<void> _check() async {
    try {
      final cookies = await ref.read(cookieVaultProvider).load();
      devLog('auth: ${cookies.length} cookies ve vaultu');
      state = cookies.isEmpty ? AuthState.loggedOut : AuthState.loggedIn;
    } catch (e) {
      devLog('auth: chyba čtení vaultu $e');
      state = AuthState.loggedOut;
    }
  }

  void set(AuthState s) {
    state = s;
    if (s != AuthState.loggedIn) return;
    // Nové přihlášení: fronta mohla zůstat pozastavená po vypršení session.
    ref.read(sessionExpiredProvider.notifier).set(false);
    ref.read(fetchQueueProvider).resume();
  }
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);
