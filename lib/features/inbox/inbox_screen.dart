import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/session/edoo_client.dart';
import '../../core/session/network_error.dart';
import '../../core/sync/cached_resource.dart';
import '../../core/theme.dart';
import '../../ui/edoo_box.dart';
import '../../ui/fade_in.dart';
import '../../ui/skeleton.dart';
import '../../ui/status_message.dart';
import '../../ui/sync_bar.dart';
import '../detail/detail_screen.dart';
import '../shell/native_routes.dart';
import '../shell/tab_reselect.dart';
import 'inbox_models.dart';
import 'inbox_repository.dart';
import 'inbox_tile.dart';

enum _Filter {
  all('Zobrazit vše'),
  unread('Nepřečtené'),
  message('Zprávy'),
  assignment('Domácí úkoly'),
  exam('Písemky, zkoušení'),
  evaluation('Hodnocení'),
  event('Události'),
  other('Ostatní');

  const _Filter(this.label);
  final String label;

  bool matches(InboxItem i) => switch (this) {
    all => true,
    unread => i.unread,
    _ => i.kind.name == name,
  };
}

/// Text bez háčků a čárek pro hledání.
String foldCz(String s) {
  const from = 'áčďéěíňóřšťúůýž', to = 'acdeeinorstuuyz';
  return s.toLowerCase().split('').map((c) {
    final i = from.indexOf(c);
    return i < 0 ? c : to[i];
  }).join();
}

/// Hláška k nepovedené akci: rozlišuje „neproběhla“ a „nevíme“.
String actionError(Object e) => switch (e) {
  UncertainResultException() =>
    'Spojení vypadlo. Zkontroluj, jestli se to provedlo.',
  SessionExpiredException() => 'Přihlášení vypršelo, zkus to za chvíli znovu',
  _ when isOfflineError(e) => 'Jsi offline, nic se nezměnilo',
  _ => 'Nepovedlo se, nic se nezměnilo',
};

class InboxScreen extends ConsumerStatefulWidget {
  const InboxScreen({super.key, this.box = InboxBox.received});
  final InboxBox box;

  @override
  ConsumerState<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends ConsumerState<InboxScreen> {
  late InboxBox _box = widget.box;
  _Filter _filter = _Filter.all;
  bool _searching = false;
  final _query = TextEditingController();
  final _scroll = ScrollController();
  ValueListenable<int>? _reselect;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final r = TabReselect.of(context);
    if (r != _reselect) {
      _reselect?.removeListener(_top);
      _reselect = r?..addListener(_top);
    }
  }

  @override
  void dispose() {
    _reselect?.removeListener(_top);
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _top() {
    if (_scroll.hasClients) {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _say(String text, {VoidCallback? undo}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          persist: false, // s tlačítkem by jinak zůstal napořád
          duration: const Duration(seconds: 6),
          action: undo == null
              ? null
              : SnackBarAction(label: 'Vrátit zpět', onPressed: undo),
        ),
      );
  }

  Future<void> _try(Future<void> Function() f) async {
    try {
      await f();
    } catch (e) {
      if (!mounted) return;
      if (e is SessionExpiredException) {
        ref.read(sessionExpiredProvider.notifier).set(true);
      }
      _say(actionError(e));
      // Po nejistém výsledku ukázat skutečný stav ze serveru.
      if (e is UncertainResultException) {
        await ref.read(inboxRepositoryProvider).received.refresh(force: true);
      }
    }
  }

  void _archive(InboxItem i) {
    final repo = ref.read(inboxRepositoryProvider);
    _say('Archivováno', undo: () => _try(() => repo.unarchive(i)));
    _try(() => repo.archiveItem(i));
  }

  void _action(InboxItem i, InboxAction a) {
    switch (a) {
      case InboxAction.reply:
        openEdooPath(context, i.replyHref!, 'Odpověď');
      case InboxAction.star:
        _try(() => ref.read(inboxRepositoryProvider).star(i, !i.starred));
      case InboxAction.archive:
        _archive(i);
    }
  }

  void _open(InboxItem i) {
    ref.read(inboxRepositoryProvider).markReadLocally(i.href);
    if (nativeRouteFor(i.href) == null) {
      openEdooPath(context, i.href, i.typeLabel);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DetailScreen(
          path: i.href,
          title: i.typeLabel,
          replyHref: i.replyHref,
        ),
      ),
    );
  }

  Future<void> _markAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Označit vše jako přečtené?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Zrušit'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Označit'),
          ),
        ],
      ),
    );
    if (ok ?? false) {
      await _try(() => ref.read(inboxRepositoryProvider).markAllRead());
    }
  }

  List<InboxItem> _visible(List<InboxItem> all) {
    final q = foldCz(_query.text.trim());
    final l = [
      for (final i in all)
        if (_filter.matches(i) &&
            (q.isEmpty ||
                foldCz('${i.title} ${i.sender} ${i.preview}').contains(q)))
          i,
    ];
    return l;
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(inboxRepositoryProvider);
    final res = repo.box(_box);
    ref.listen(pageRefreshProvider, (_, _) => res.refresh());
    final st = ref.watch(inboxProvider(_box)).value;
    final data = st?.data;
    final received = _box == InboxBox.received;

    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                controller: _query,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Hledat název, odesílatele…',
                  border: InputBorder.none,
                ),
                onChanged: (_) => setState(() {}),
              )
            : const Text('Schránka'),
        actions: [
          IconButton(
            tooltip: _searching ? 'Zavřít hledání' : 'Hledat',
            icon: Icon(_searching ? Icons.close : Icons.search),
            onPressed: () => setState(() {
              _searching = !_searching;
              _query.clear();
            }),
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
                key: ValueKey('${_box.name}-${data == null}'),
                child: _body(st, data, res, received),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(
    ResourceState<List<InboxItem>>? st,
    List<InboxItem>? data,
    CachedResource<List<InboxItem>> res,
    bool received,
  ) {
    if (data == null) {
      final failed =
          st != null && !st.refreshing && (st.offline || st.error != null);
      return failed
          ? LoadFailed(
              state: st,
              errorText: 'Schránku se nepodařilo načíst',
              onRetry: () => res.refresh(force: true),
            )
          : const _InboxSkeleton();
    }
    final items = _visible(data);
    Widget centered(Widget child) => Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1000),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: child,
        ),
      ),
    );
    return ListView.builder(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: items.isEmpty ? 2 : items.length + 1,
      itemBuilder: (_, n) {
        if (n == 0) {
          return centered(
            SizedBox(width: double.infinity, child: _header(data, received)),
          );
        }
        if (items.isEmpty) {
          return centered(
            const Padding(
              padding: EdgeInsets.only(top: 48),
              child: Text(
                'Nic tu není',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
            ),
          );
        }
        final i = items[n - 1];
        final tile = InboxTile(
          item: i,
          onTap: () => _open(i),
          onAction: received ? (a) => _action(i, a) : null,
        );
        return KeyedSubtree(
          key: ValueKey(i.key),
          child: centered(
            !received
                ? tile
                : Dismissible(
                    key: ValueKey('d${i.key}'),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      decoration: BoxDecoration(
                        color: context.edoo.accent,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 24),
                      child: const Icon(
                        Icons.inventory_2_outlined,
                        color: Colors.white,
                      ),
                    ),
                    onDismissed: (_) => _archive(i),
                    child: tile,
                  ),
          ),
        );
      },
    );
  }

  static const _boxNames = {
    InboxBox.received: 'Přijaté',
    InboxBox.sent: 'Odeslané',
    InboxBox.archive: 'Archiv',
  };

  /// Nadpis, filtr a tlačítka jako nad seznamem na webu.
  Widget _header(List<InboxItem> data, bool received) {
    final e = context.edoo;
    final unread = data.where((i) => i.unread).length;
    int count(_Filter f) => data.where(f.matches).length;

    /// „Zobrazit vše (0/136)“ – nepřečtené oranžově.
    Widget name(_Filter f) => Text.rich(
      TextSpan(
        text: '${f.label} (',
        children: [
          if (f == _Filter.all)
            TextSpan(
              text: '$unread',
              style: const TextStyle(
                color: Color(0xFFFFB03A),
                fontWeight: FontWeight.w700,
              ),
            ),
          if (f == _Filter.all) const TextSpan(text: '/'),
          TextSpan(text: '${count(f)})'),
        ],
      ),
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 15),
    );

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth >= 640;
          final filter = SizedBox(
            width: 220,
            child: PopupMenuButton<_Filter>(
              key: const Key('filter'),
              tooltip: 'Co zobrazit',
              position: PopupMenuPosition.under,
              onSelected: (f) => setState(() => _filter = f),
              itemBuilder: (_) => [
                for (final f in _Filter.values)
                  if (f.index <= _Filter.unread.index || count(f) > 0)
                    PopupMenuItem(value: f, child: name(f)),
              ],
              child: EdooBox(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 9, 8, 9),
                  child: Row(
                    children: [
                      Expanded(child: name(_filter)),
                      Icon(Icons.keyboard_arrow_down, color: e.accent),
                    ],
                  ),
                ),
              ),
            ),
          );
          final buttons = [
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF377FEA),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              onPressed: () =>
                  openEdooPath(context, '/messages/new', 'Nová zpráva'),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.mail_outline, size: 18),
                  SizedBox(width: 8),
                  Text(
                    'Nová zpráva',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
            if (received)
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: paleBlue(context),
                  foregroundColor: e.accent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                onPressed: unread == 0 ? null : _markAll,
                child: const Text(
                  'Vše je přečtené',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
          ];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PopupMenuButton<InboxBox>(
                key: const Key('box'),
                tooltip: 'Přijaté, odeslané, archiv',
                position: PopupMenuPosition.under,
                onSelected: (b) => setState(() {
                  _box = b;
                  _filter = _Filter.all;
                }),
                itemBuilder: (_) => [
                  for (final b in InboxBox.values)
                    PopupMenuItem(value: b, child: Text(_boxNames[b]!)),
                ],
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _boxNames[_box]!,
                      style: const TextStyle(
                        fontSize: 29,
                        height: 1.3,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Icon(Icons.keyboard_arrow_down, color: e.accent),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (wide)
                Row(
                  children: [
                    filter,
                    const Spacer(),
                    for (final b in buttons)
                      Padding(
                        padding: const EdgeInsets.only(left: 12),
                        child: b,
                      ),
                  ],
                )
              else ...[
                filter,
                const SizedBox(height: 12),
                Wrap(spacing: 12, runSpacing: 8, children: buttons),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _InboxSkeleton extends StatelessWidget {
  const _InboxSkeleton();

  @override
  Widget build(BuildContext context) => Skeleton(
    child: ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: const [
        SkeletonBox(width: 160, height: 34),
        SizedBox(height: 12),
        SkeletonBox(width: 220, height: 40),
        SizedBox(height: 20),
        SkeletonBox(height: 140, radius: 6),
        SizedBox(height: 16),
        SkeletonBox(height: 140, radius: 6),
        SizedBox(height: 16),
        SkeletonBox(height: 140, radius: 6),
      ],
    ),
  );
}
