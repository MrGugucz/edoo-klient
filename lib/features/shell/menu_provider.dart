import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/sync/cached_resource.dart';
import 'menu_parser.dart';

/// Menu školy z hlavní stránky; mění se zřídka, proto platí den.
final menuResourceProvider = Provider<CachedResource<List<MenuItem>>>((ref) {
  final client = ref.watch(edooClientProvider);
  return CachedResource<List<MenuItem>>(
    key: 'menu',
    cache: ref.watch(cacheStoreProvider),
    queue: ref.watch(fetchQueueProvider),
    maxAge: const Duration(days: 1),
    fetch: () async => parseMainMenu(await client.getHtml('/')),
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
