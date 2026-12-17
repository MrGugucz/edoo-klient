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
    (ref) => throw UnimplementedError('cacheDirProvider není přepsán'));

final cacheStoreProvider =
    Provider<CacheStore>((ref) => CacheStore(ref.watch(cacheDirProvider)));

class SessionExpiredNotifier extends Notifier<bool> {
  @override
  bool build() => false;
  void set(bool v) => state = v;
}

final sessionExpiredProvider =
    NotifierProvider<SessionExpiredNotifier, bool>(SessionExpiredNotifier.new);

final fetchQueueProvider = Provider<FetchQueue>((ref) => FetchQueue(
      onSessionExpired: () =>
          ref.read(sessionExpiredProvider.notifier).set(true),
    ));

final edooClientProvider = Provider<EdooClient>((ref) => EdooClient(
      host: ref.watch(settingsProvider.select((s) => s.schoolHost)),
      vault: ref.watch(cookieVaultProvider),
    ));

enum AuthState { unknown, loggedOut, loggedIn }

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

  void set(AuthState s) => state = s;
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(AuthNotifier.new);
