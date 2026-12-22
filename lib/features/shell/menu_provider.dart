import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/sync/cached_resource.dart';
import 'menu_parser.dart';

/// Hlavní stránka. Přehled i menu ji chtějí při startu naráz → stáhne se
/// jen jednou.
final homePageProvider = Provider<Future<String> Function()>((ref) {
  final client = ref.watch(edooClientProvider);
  Future<String>? running;
  return () =>
      running ??= client.getHtml('/').whenComplete(() => running = null);
});

/// Menu školy z hlavní stránky; mění se zřídka, proto platí den.
final menuResourceProvider = Provider<CachedResource<List<MenuItem>>>((ref) {
  final home = ref.watch(homePageProvider);
  return CachedResource<List<MenuItem>>(
    key: 'menu',
    cache: ref.watch(cacheStoreProvider),
    queue: ref.watch(fetchQueueProvider),
    maxAge: const Duration(days: 1),
    fetch: () async => parseMainMenu(await home()),
    toJson: (v) => [for (final m in v) m.toJson()],
    fromJson: (j) => [
      for (final m in (j as List))
        MenuItem.fromJson((m as Map).cast<String, dynamic>()),
    ],
  );
});

final menuProvider = StreamProvider<ResourceState<List<MenuItem>>>(
  (ref) => ref.watch(menuResourceProvider).watch(),
);
