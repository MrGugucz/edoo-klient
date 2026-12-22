import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/session/edoo_client.dart';
import '../../core/session/network_error.dart';
import '../../core/sync/cached_resource.dart';
import '../../core/theme.dart';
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
  all('Vše'),
  unread('Nepřečtené'),
  message('Zprávy'),
  assignment('Úkoly'),
  exam('Písemky'),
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
    return [...l.where((i) => i.starred), ...l.where((i) => !i.starred)];
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(inboxRepositoryProvider);
    final res = repo.box(_box);
    ref.listen(pageRefreshProvider, (_, _) => res.refresh());
    final st = ref.watch(inboxProvider(_box)).value;
    final data = st?.data;
    final now = ref.watch(clockProvider)();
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
          if (received && (data?.any((i) => i.unread) ?? false))
            IconButton(
              tooltip: 'Vše je přečtené',
              icon: const Icon(Icons.done_all),
              onPressed: _markAll,
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Nová zpráva',
        onPressed: () => openEdooPath(context, '/messages/new', 'Nová zpráva'),
        child: const Icon(Icons.edit),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
            child: SegmentedButton<InboxBox>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: InboxBox.received, label: Text('Přijaté')),
                ButtonSegment(value: InboxBox.sent, label: Text('Odeslané')),
                ButtonSegment(value: InboxBox.archive, label: Text('Archiv')),
              ],
              selected: {_box},
              onSelectionChanged: (v) => setState(() {
                _box = v.first;
                _filter = _Filter.all;
              }),
            ),
          ),
          if (data != null && data.isNotEmpty)
            SizedBox(
              height: 46,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final f in _Filter.values)
                    if (f == _Filter.all || data.any(f.matches) || f == _filter)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          showCheckmark: false,
                          label: Text(
                            '${f.label} ${data.where(f.matches).length}',
                          ),
                          selected: _filter == f,
                          onSelected: (_) => setState(() => _filter = f),
                        ),
                      ),
                ],
              ),
            ),
          SyncBar(state: st as ResourceState<Object?>?),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => res.refresh(force: true),
              child: FadeIn(
                key: ValueKey('${_box.name}-${data == null}'),
                child: _body(st, data, res, now, received),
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
    DateTime now,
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
    if (items.isEmpty) {
      return const StatusMessage(
        icon: Icons.inbox_outlined,
        text: 'Nic tu není',
      );
    }
    return ListView.separated(
      controller: _scroll,
      padding: const EdgeInsets.only(bottom: 88), // místo pro tlačítko
      itemCount: items.length,
      separatorBuilder: (_, _) =>
          Divider(height: 1, indent: 62, color: context.edoo.cardBorder),
      itemBuilder: (_, n) {
        final i = items[n];
        final tile = InboxTile(
          key: ValueKey(i.key),
          item: i,
          now: now,
          onTap: () => _open(i),
          onAction: received ? (a) => _action(i, a) : null,
        );
        if (!received) return tile;
        return Dismissible(
          key: ValueKey('d${i.key}'),
          direction: DismissDirection.endToStart,
          background: Container(
            color: context.edoo.accent,
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 24),
            child: const Icon(Icons.archive_outlined, color: Colors.white),
          ),
          onDismissed: (_) => _archive(i),
          child: tile,
        );
      },
    );
  }
}

class _InboxSkeleton extends StatelessWidget {
  const _InboxSkeleton();

  @override
  Widget build(BuildContext context) => Skeleton(
    child: ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(12),
      children: [
        for (var i = 0; i < 9; i++)
          const Padding(
            padding: EdgeInsets.only(bottom: 18),
            child: Row(
              children: [
                SkeletonBox(width: 38, height: 38, radius: 19),
                SizedBox(width: 12),
                Expanded(child: SkeletonBox(height: 38)),
              ],
            ),
          ),
      ],
    ),
  );
}
