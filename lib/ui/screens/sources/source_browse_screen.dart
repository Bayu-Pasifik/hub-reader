import 'package:material_ui/material_ui.dart';
import '../../../core/i18n/strings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../sources/source.dart';
import '../../../state/source_providers.dart';
import '../../router.dart';
import '../../../state/browse_layout_provider.dart';
import '../../../state/pinned_sources_provider.dart';
import '../../widgets/browse_layout.dart';
import '../../widgets/source_widgets.dart';
import '../../widgets/cover_hero.dart';
import '../../widgets/state_views.dart';

/// Jelajah satu sumber: tab Populer / Terbaru + pencarian.
class SourceBrowseScreen extends ConsumerStatefulWidget {
  const SourceBrowseScreen({super.key, required this.sourceId, this.genre});

  final String sourceId;

  /// Genre dari ketukan di detail seri: dipakai sebagai filter bila sumber punya
  /// filter genre yang cocok, selain itu sebagai kata pencarian.
  final String? genre;

  @override
  ConsumerState<SourceBrowseScreen> createState() => _SourceBrowseScreenState();
}

class _SourceBrowseScreenState extends ConsumerState<SourceBrowseScreen> {
  final _searchController = TextEditingController();
  bool _searching = false;
  bool _focusSearch = false;

  /// Query yang sudah dikirim (Enter). Kosong + tanpa filter = tampilkan tab.
  String _submitted = '';
  FilterValues _filters = FilterValues.empty;

  @override
  void initState() {
    super.initState();
    final genre = widget.genre;
    if (genre != null && genre.isNotEmpty) _applyGenre(genre);
    // Catat sebagai sumber terakhir dipakai (provider tidak boleh diubah saat build).
    Future.microtask(() {
      if (mounted) ref.read(recentComicSourcesProvider.notifier).touch(widget.sourceId);
    });
  }

  Future<void> _applyGenre(String genre) async {
    List<FilterDef> defs = const [];
    try {
      defs = await ref.read(sourceFiltersProvider(widget.sourceId).future);
    } on Object {
      // tanpa filter: jatuh ke pencarian teks
    }
    if (!mounted) return;
    final match = filterForGenre(defs, genre);
    setState(() {
      if (match != null) {
        _filters = match;
      } else {
        _searching = true;
        _searchController.text = genre;
        _submitted = genre;
      }
    });
    if (match == null) {
      // Tanpa filter genre, hasilnya hanya judul yang memuat kata itu; beri tahu agar tidak menyesatkan.
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(trp('Sumber ini tidak punya filter genre "{genre}", jadi mencari judul yang memuat kata itu', {'genre': genre})),
          duration: const Duration(seconds: 5),
        ));
    }
  }

  Future<void> _openFilters(MangaSource source) async {
    final result = await showModalBottomSheet<FilterValues>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _FilterSheet(sourceId: source.id, initial: _filters),
    );
    if (result != null && mounted) setState(() => _filters = result);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _closeSearch() => setState(() {
        _searching = false;
        _submitted = '';
        _searchController.clear();
      });

  @override
  Widget build(BuildContext context) {
    final source = ref.watch(sourceProvider(widget.sourceId));
    if (source == null) {
      return Scaffold(
        appBar: AppBar(),
        body: EmptyView(title: tr('Sumber tidak ditemukan')),
      );
    }

    final tabs = [
      (label: tr('Populer'), listing: SourceListing.popular),
      if (source.supportsLatest) (label: tr('Terbaru'), listing: SourceListing.latest),
    ];
    final showResults = _submitted.isNotEmpty || !_filters.isEmpty;

    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: _searching
              ? TextField(
                  controller: _searchController,
                  // Fokus otomatis hanya saat pengguna sendiri mengetuk ikon cari;
                  // kata dari genre tidak boleh memunculkan keyboard (juga saat kembali).
                  autofocus: _focusSearch,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: trp('Cari di {name}…', {'name': source.name}),
                    border: InputBorder.none,
                  ),
                  onSubmitted: (text) => setState(() => _submitted = text.trim()),
                )
              : Text(source.name),
          actions: [
            IconButton(
              tooltip: tr('Tampilan'),
              icon: const Icon(Icons.grid_view_outlined),
              onPressed: () => showBrowseLayoutSheet(
                context,
                provider: comicBrowseLayoutProvider,
                title: tr('Tampilan jelajah komik'),
              ),
            ),
            IconButton(
              tooltip: tr('Filter'),
              icon: Badge(
                isLabelVisible: !_filters.isEmpty,
                label: Text('${_filters.activeCount}'),
                child: const Icon(Icons.tune),
              ),
              onPressed: () => _openFilters(source),
            ),
            IconButton(
              tooltip: _searching ? tr('Tutup pencarian') : tr('Cari'),
              icon: Icon(_searching ? Icons.close : Icons.search),
              onPressed: _searching
                  ? _closeSearch
                  : () => setState(() {
                        _searching = true;
                        _focusSearch = true;
                      }),
            ),
          ],
          bottom: showResults
              ? null
              : TabBar(tabs: [for (final t in tabs) Tab(text: t.label)]),
        ),
        body: showResults
            ? _MangaGrid(
                key: ValueKey('search:$_submitted:$_filters'),
                source: source,
                listKey: (
                  sourceId: source.id,
                  listing: SourceListing.search,
                  query: _submitted,
                  filters: _filters,
                ),
              )
            : TabBarView(
                children: [
                  for (final t in tabs)
                    _MangaGrid(
                      source: source,
                      listKey: (
                        sourceId: source.id,
                        listing: t.listing,
                        query: '',
                        filters: FilterValues.empty,
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

class _MangaGrid extends ConsumerWidget {
  const _MangaGrid({super.key, required this.source, required this.listKey});

  final MangaSource source;
  final SourceListKey listKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(sourceListProvider(listKey));
    final notifier = ref.read(sourceListProvider(listKey).notifier);
    final headers = source.imageHeaders();

    if (state.error != null) {
      return SourceErrorView(
        error: state.error!,
        onRetry: notifier.refresh,
        verifyUrl: source.baseUrl,
        reportSource: (name: source.name, id: source.id, baseUrl: source.baseUrl),
      );
    }
    if (state.isLoading && state.items.isEmpty) {
      return const BrowseSkeleton();
    }
    if (state.isEmpty) {
      return EmptyView(
        icon: Icons.search_off_rounded,
        title: listKey.listing == SourceListing.search
            ? trp('Tidak ada hasil untuk "{query}"', {'query': listKey.query})
            : tr('Belum ada judul'),
      );
    }

    final showFooter = state.hasNextPage || state.loadMoreError != null;

    return RefreshIndicator(
      onRefresh: notifier.refresh,
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          // Ditunda: notifikasi scroll bisa terjadi saat layout.
          if (n.metrics.extentAfter < 600) Future.microtask(notifier.loadMore);
          return false;
        },
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            BrowseSliver(
              layout: ref.watch(comicBrowseLayoutProvider),
              headers: headers,
              itemCount: state.items.length,
              itemAt: (i) {
                final manga = state.items[i];
                return BrowseItem(
                  title: manga.title,
                  cover: manga.thumbnailUrl,
                  heroTag: coverHeroTagAt(state.items, i, source.id, (m) => m.url),
                  onTap: () => context.push(
                    sourceMangaLocation(source.id, manga.url),
                    extra: SeriesPreview(title: manga.title, coverUrl: manga.thumbnailUrl),
                  ),
                );
              },
            ),
            if (showFooter)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 24),
                  child: state.loadMoreError != null
                      ? SourceErrorView(
                          compact: true,
                          error: state.loadMoreError!,
                          onRetry: () => notifier.loadMore(retry: true),
                          verifyUrl: source.baseUrl,
                          reportSource: (name: source.name, id: source.id, baseUrl: source.baseUrl),
                        )
                      : LoadMoreFooter(onShown: notifier.loadMore),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Lembar filter: chip pilih-satu & pilih-banyak dari definisi sumber.
class _FilterSheet extends ConsumerStatefulWidget {
  const _FilterSheet({required this.sourceId, required this.initial});

  final String sourceId;
  final FilterValues initial;

  @override
  ConsumerState<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends ConsumerState<_FilterSheet> {
  late FilterValues _values = widget.initial;

  @override
  Widget build(BuildContext context) {
    final defs = ref.watch(sourceFiltersProvider(widget.sourceId));
    final theme = Theme.of(context);

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
        child: defs.when(
          // Coba lagi dari layar error: tampilkan loading (jangan tetap di layar error sampai selesai).
          skipLoadingOnRefresh: !defs.hasError,
          loading: () => const SizedBox(height: 200, child: LoadingView()),
          error: (error, _) => SourceErrorView(
            compact: true,
            error: error,
            onRetry: () => ref.invalidate(sourceFiltersProvider(widget.sourceId)),
          ),
          data: (list) => list.isEmpty
              ? SizedBox(height: 200, child: EmptyView(compact: true, title: tr('Sumber ini tidak punya filter')))
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                        children: [
                          for (final def in list) ...[
                            Padding(
                              padding: const EdgeInsets.only(top: 12, bottom: 6),
                              child: Text(tr(def.label), style: theme.textTheme.titleSmall),
                            ),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final option in def.options)
                                  switch (def) {
                                    SelectFilterDef() => ChoiceChip(
                                        label: Text(tr(option.label)),
                                        selected: (_values.single(def.key) ?? '') == option.value,
                                        onSelected: (_) => setState(
                                          () => _values = _values.withSingle(def.key, option.value),
                                        ),
                                      ),
                                    MultiSelectFilterDef() => FilterChip(
                                        label: Text(tr(option.label)),
                                        selected: _values.multi(def.key).contains(option.value),
                                        onSelected: (_) => setState(
                                          () => _values = _values.toggleMulti(def.key, option.value),
                                        ),
                                      ),
                                  },
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      child: Row(
                        children: [
                          OutlinedButton(
                            onPressed: _values.isEmpty ? null : () => setState(() => _values = FilterValues.empty),
                            child: Text(tr('Reset')),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: FilledButton(
                              onPressed: () => Navigator.pop(context, _values),
                              child: Text(_values.isEmpty ? tr('Terapkan') : trp('Terapkan ({n})', {'n': _values.activeCount})),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
