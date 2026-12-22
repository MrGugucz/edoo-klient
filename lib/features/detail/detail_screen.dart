import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/sync/cached_resource.dart';
import '../../ui/fade_in.dart';
import '../../ui/skeleton.dart';
import '../../ui/status_message.dart';
import '../../ui/sync_bar.dart';
import '../shell/fallback_page.dart';
import '../shell/native_routes.dart';
import 'detail_models.dart';
import 'detail_parser.dart';
import 'detail_view.dart';
import 'open_file.dart';

final detailResourceProvider =
    Provider.family<CachedResource<DetailPage>, String>((ref, path) {
      final client = ref.watch(edooClientProvider);
      return CachedResource<DetailPage>(
        key: 'detail:v2:$path',
        cache: ref.watch(cacheStoreProvider),
        queue: ref.watch(fetchQueueProvider),
        maxAge: const Duration(minutes: 10),
        fetch: () async => parseDetail(await client.getHtml(path)),
        toJson: (d) => d.toJson(),
        fromJson: (j) => DetailPage.fromJson((j! as Map).cast()),
      );
    });

final detailProvider = StreamProvider.family<ResourceState<DetailPage>, String>(
  (ref, path) => ref.watch(detailResourceProvider(path)).watch(),
);

/// Nativní detail položky. Když stránce nerozumí, ukáže původní web.
class DetailScreen extends ConsumerWidget {
  const DetailScreen({
    super.key,
    required this.path,
    this.title = 'Detail',
    this.replyHref,
  });

  final String path;

  /// Titulek, než se detail stáhne.
  final String title;

  /// Odpověď známá ze Schránky (detail zprávy odkaz sám nemá).
  final String? replyHref;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(detailProvider(path)).value;
    final d = st?.data;
    if (d == null && st?.error is FormatException) {
      return FallbackPage(path: path, title: title, showAppBar: true);
    }
    void web() => Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => FallbackPage(
          path: path,
          title: d?.heading ?? title,
          showAppBar: true,
        ),
      ),
    );
    final reply = d?.replyHref ?? replyHref;
    final res = ref.read(detailResourceProvider(path));
    return Scaffold(
      appBar: AppBar(
        title: Text(d?.heading ?? title),
        actions: [
          if (reply != null)
            IconButton(
              tooltip: 'Odpovědět',
              icon: const Icon(Icons.reply),
              onPressed: () => openEdooPath(context, reply, 'Odpověď'),
            ),
          IconButton(
            tooltip: 'Původní stránka',
            icon: const Icon(Icons.public),
            onPressed: web,
          ),
        ],
      ),
      body: Column(
        children: [
          SyncBar(state: st as ResourceState<Object?>?),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => res.refresh(force: true),
              child: FadeIn(
                key: ValueKey(d == null),
                child: d != null
                    ? SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 820),
                            child: DetailView(
                              detail: d,
                              onLink: (u) => openAnyLink(context, ref, u),
                              onFile: (f) => openAttachment(
                                context,
                                ref,
                                Uri.parse(
                                  'https://${ref.read(edooClientProvider).host}',
                                ).resolve(f.href),
                                name: f.name,
                              ),
                              onWeb: web,
                              onReply: reply == null
                                  ? null
                                  : () =>
                                        openEdooPath(context, reply, 'Odpověď'),
                            ),
                          ),
                        ),
                      )
                    : st != null &&
                          !st.refreshing &&
                          (st.offline || st.error != null)
                    ? LoadFailed(
                        state: st,
                        errorText: 'Detail se nepodařilo načíst',
                        onRetry: () => res.refresh(force: true),
                      )
                    : const _DetailSkeleton(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton();

  @override
  Widget build(BuildContext context) => const Skeleton(
    child: Padding(
      padding: EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SkeletonBox(width: 240, height: 24),
          SizedBox(height: 16),
          SkeletonBox(height: 120),
          SizedBox(height: 16),
          SkeletonBox(width: 200, height: 16),
        ],
      ),
    ),
  );
}
