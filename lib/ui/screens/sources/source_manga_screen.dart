import '../../widgets/swipe_chapter.dart';
import '../../widgets/menu_items.dart';
import '../../haptics.dart';
import 'package:material_ui/material_ui.dart';
import '../../widgets/series_info_widgets.dart';
import '../../../core/i18n/strings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/formatters.dart';
import '../../../data/models/download.dart';
import '../../../data/models/source_library.dart';
import '../../../sources/html_utils.dart' show parseChapterNumber;
import '../../../sources/local/local_source.dart';
import '../../../sources/models.dart';
import '../../../sources/scanlator.dart';
import '../../../state/core_providers.dart';
import '../../../state/bookmarks_provider.dart';
import '../../../state/download_providers.dart';
import '../../../state/source_library_providers.dart';
import '../../../state/similar_series.dart';
import '../../../state/source_providers.dart';
import '../../deep_links.dart';
import '../../router.dart';
import '../../widgets/category_sheet.dart';
import '../../widgets/layout.dart';
import '../../widgets/series_notes.dart';
import '../../widgets/series_info_editor.dart';
import '../../../state/series_overrides.dart';
import '../../widgets/source_widgets.dart';
import '../../widgets/cover_hero.dart';
import '../../widgets/state_views.dart';
import '../tracker_screens.dart';

/// Detail seri dari sumber on-device + daftar bab.
class SourceMangaScreen extends ConsumerStatefulWidget {
  const SourceMangaScreen({super.key, required this.sourceId, required this.url, this.preview});

  final String sourceId;
  final String url;

  /// Sampul + judul dari daftar asal; tampil langsung selama detail dimuat.
  final SeriesPreview? preview;

  @override
  ConsumerState<SourceMangaScreen> createState() => _SourceMangaScreenState();
}

class _SourceMangaScreenState extends ConsumerState<SourceMangaScreen> {

  /// Situs mengurutkan terbaru dulu; pengguna bisa membalik.
  bool _oldestFirst = false;

  /// Tampilkan hanya bab ber-bookmark.
  bool _onlyBookmarked = false;

  /// Header (sampul + judul besar) sudah tergulir keluar layar: judul baru muncul di app bar.
  /// Sebelumnya judul app bar selalu tampil dan terpotong, padahal sama dengan judul di header.
  bool _headerScrolledOut = false;

  /// Tombol Mulai baca/Lanjutkan menyingkir saat daftar bab digulir ke bawah dan muncul lagi
  /// saat digulir ke atas, supaya tidak menutupi tombol unduh di baris bab.
  bool _fabVisible = true;

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    final past = n.metrics.pixels > 220;
    var fab = _fabVisible;
    if (n is ScrollUpdateNotification) {
      final delta = n.scrollDelta ?? 0;
      if (delta > 4) fab = false;
      if (delta < -4 || n.metrics.pixels <= 0) fab = true;
    }
    if (past != _headerScrolledOut || fab != _fabVisible) {
      setState(() {
        _headerScrolledOut = past;
        _fabVisible = fab;
      });
    }
    return false;
  }

  Widget? _hideOnScroll(Widget? fab) => fab == null
      ? null
      : IgnorePointer(
          ignoring: !_fabVisible,
          child: AnimatedSlide(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            offset: _fabVisible ? Offset.zero : const Offset(0, 2),
            child: AnimatedOpacity(duration: const Duration(milliseconds: 180), opacity: _fabVisible ? 1 : 0, child: fab),
          ),
        );

  String get _seriesId => '${widget.sourceId}|${widget.url}';

  /// Grup scanlation yang disembunyikan (disimpan per seri).
  late Set<String> _hiddenGroups = ScanlatorFilter.read(ref.read(sharedPreferencesProvider), _seriesId);

  Future<void> _scanlatorDialog(SourceMangaDetails manga) async {
    final counts = groupCounts(manga.chapters);
    final hidden = {..._hiddenGroups};
    final result = await showDialog<Set<String>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(tr('Filter scanlator')),
          contentPadding: const EdgeInsets.only(top: 12),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final e in counts.entries)
                CheckboxListTile(
                  value: !hidden.contains(e.key),
                  onChanged: (v) => setState(() => v == true ? hidden.remove(e.key) : hidden.add(e.key)),
                  title: Text(e.key),
                  subtitle: Text(trp('{n} bab', {'n': e.value})),
                ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, <String>{}), child: Text(tr('Tampilkan semua'))),
            FilledButton(onPressed: () => Navigator.pop(context, hidden), child: Text(tr('Simpan'))),
          ],
        ),
      ),
    );
    if (result == null) return;
    await ScanlatorFilter.write(ref.read(sharedPreferencesProvider), _seriesId, result);
    if (mounted) setState(() => _hiddenGroups = result);
  }

  /// Tekan lama bab: tandai dibaca / bookmark.
  Future<void> _chapterActions(SourceChapter chapter, {required bool done, required bool bookmarked}) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(chapter.name, style: Theme.of(context).textTheme.titleMedium),
            ),
            ListTile(
              leading: Icon(done ? Icons.remove_done : Icons.done_all),
              title: Text(done ? tr('Tandai belum dibaca') : tr('Tandai sudah dibaca')),
              onTap: () => Navigator.pop(context, 'read'),
            ),
            ListTile(
              leading: Icon(bookmarked ? Icons.bookmark_remove_outlined : Icons.bookmark_add_outlined),
              title: Text(bookmarked ? tr('Hapus bookmark') : tr('Bookmark bab ini')),
              onTap: () => Navigator.pop(context, 'bookmark'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    final String message;
    if (action == 'read') {
      await ref.read(sourceProgressProvider.notifier).setDone(_key, chapter.url, done: !done);
      message = done ? trp('{name} ditandai belum dibaca', {'name': chapter.name}) : trp('{name} ditandai sudah dibaca', {'name': chapter.name});
    } else {
      final now = await ref.read(chapterBookmarksProvider.notifier).toggle(_key, chapter.url);
      message = now ? trp('{name} di-bookmark', {'name': chapter.name}) : trp('Bookmark {name} dihapus', {'name': chapter.name});
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), duration: const Duration(seconds: 2)));
  }

  /// Geser bab: balik status dibaca, dengan Urungkan di snackbar.
  Future<void> _toggleRead(SourceChapter chapter, bool done) async {
    final notifier = ref.read(sourceProgressProvider.notifier);
    await notifier.setDone(_key, chapter.url, done: !done);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(done
            ? trp('{name} ditandai belum dibaca', {'name': chapter.name})
            : trp('{name} ditandai sudah dibaca', {'name': chapter.name})),
        duration: const Duration(seconds: 3),
        action: SnackBarAction(
          label: tr('Urungkan'),
          onPressed: () => notifier.setDone(_key, chapter.url, done: done),
        ),
      ));
  }

  SourceMangaKey get _key => (sourceId: widget.sourceId, url: widget.url);

  String? _syncedFor;

  /// Selaraskan judul/sampul favorit dengan data terbaru (sekali per muat).
  void _syncFavorite(SourceMangaDetails manga) {
    final stamp = '${manga.title}|${manga.thumbnailUrl}';
    if (_syncedFor == stamp) return;
    _syncedFor = stamp;
    final item = SourceLibraryItem.fromDetails(widget.sourceId, widget.url, manga);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(sourceFavoritesProvider.notifier).refreshItem(item);
    });
  }

  Future<void> _deleteLocal(LocalSource source, SourceMangaDetails manga) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(trp('Hapus "{name}"?', {'name': manga.title})),
        content: Text(tr('File komik di perangkat ikut dihapus dan tidak bisa dikembalikan.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Batal'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(tr('Hapus'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await source.deleteSeries(widget.url);
    if (ref.read(isSourceFavoriteProvider(_key))) {
      ref.read(sourceFavoritesProvider.notifier).toggle(SourceLibraryItem.fromDetails(widget.sourceId, widget.url, manga));
    }
    ref.invalidate(sourceListProvider);
    if (mounted) context.pop();
  }

  Future<void> _toggleFavorite(SourceMangaDetails manga) async {
    final item = SourceLibraryItem.fromDetails(widget.sourceId, widget.url, manga);
    final wasFavorite = ref.read(isSourceFavoriteProvider(_key));
    if (!wasFavorite && !await confirmAddDuplicateFavorite(context, ref, item)) return;
    if (!mounted) return;
    Haptics.tap();
    final favorites = ref.read(sourceFavoritesProvider.notifier);
    final removed = wasFavorite ? ref.read(sourceFavoritesProvider).where((e) => e.item.key == item.key).firstOrNull : null;
    favorites.toggle(item);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(wasFavorite ? tr('Dihapus dari favorit') : tr('Ditambahkan ke favorit')),
        duration: const Duration(seconds: 4),
        persist: false,
        action: wasFavorite
            ? (removed == null ? null : SnackBarAction(label: tr('Urungkan'), onPressed: () => favorites.restore(removed)))
            : SnackBarAction(label: tr('Kategori'), onPressed: () => showCategorySheet(context, item.key)),
      ));
  }

  /// Unduh massal. [unreadOnly]: lewati bab yang sudah selesai dibaca.
  /// [limit]: hanya N bab berikutnya setelah bab terakhir dibaca.
  void _downloadMany(SourceMangaDetails manga, {int? limit}) {
    final progress = ref.read(sourceSeriesProgressProvider(_key));
    final lastRead = ref.read(sourceLastReadProvider(_key));
    // Urut lama → baru supaya antrean mengikuti urutan baca.
    var chapters = [for (final c in manga.chapters.reversed) if (chapterVisible(c, _hiddenGroups)) c];
    if (limit != null && lastRead != null) {
      final from = chapters.indexWhere((c) => c.url == lastRead.chapterUrl);
      if (from >= 0) chapters = chapters.sublist(from + 1);
    }
    chapters = chapters.where((c) => !(progress[c.url]?.done ?? false)).toList();
    if (limit != null) chapters = chapters.take(limit).toList();
    ref.read(downloadQueueProvider.notifier).enqueue(
          sourceId: widget.sourceId,
          mangaUrl: widget.url,
          manga: manga,
          chapters: chapters,
        );
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(trp('{n} bab masuk antrean unduhan', {'n': chapters.length}))));
  }

  void _openChapter(String chapterUrl) => context.push(sourceReaderLocation(widget.sourceId, widget.url, chapterUrl));

  @override
  Widget build(BuildContext context) {
    final source = ref.watch(sourceProvider(widget.sourceId));
    final rawDetails = ref.watch(sourceDetailsProvider(_key));
    final details = rawDetails.whenData((d) => applyMangaOverride(d, ref.watch(seriesOverrideProvider(_key))));
    final headers = source?.imageHeaders() ?? const <String, String>{};
    final isFavorite = ref.watch(isSourceFavoriteProvider(_key));
    final lastRead = ref.watch(sourceLastReadProvider(_key));
    final progress = ref.watch(sourceSeriesProgressProvider(_key));
    final bookmarks = ref.watch(seriesBookmarksProvider(_key));
    final loaded = details.valueOrNull;
    if (loaded != null) _syncFavorite(loaded);

    return Scaffold(
      appBar: AppBar(
        // Layar lebar: header selalu terlihat di panel kiri, jadi judul app bar disembunyikan.
        title: loaded == null
            ? Text(source?.name ?? '')
            : AnimatedOpacity(
                duration: const Duration(milliseconds: 150),
                opacity: _headerScrolledOut && MediaQuery.sizeOf(context).width < twoPaneBreakpoint ? 1 : 0,
                child: Text(
                  loaded.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 18),
                ),
              ),
        actions: [
          if (loaded != null)
            IconButton(
              tooltip: isFavorite ? tr('Hapus dari favorit') : tr('Tambah ke favorit'),
              icon: FavoriteIcon(isFavorite: isFavorite),
              onPressed: () => _toggleFavorite(loaded),
            ),
          if (loaded != null && source is! LocalSource)
            PopupMenuButton<int?>(
              tooltip: tr('Unduh'),
              icon: const Icon(Icons.download_outlined),
              onSelected: (limit) => _downloadMany(loaded, limit: limit == 0 ? null : limit),
              itemBuilder: (_) => [
                PopupMenuItem(value: 5, child: Text(tr('Unduh 5 bab berikutnya'))),
                PopupMenuItem(value: 0, child: Text(tr('Unduh semua yang belum dibaca'))),
              ],
            ),
          IconButton(
            tooltip: _oldestFirst ? tr('Urutkan terbaru dulu') : tr('Urutkan terlama dulu'),
            icon: Icon(_oldestFirst ? Icons.arrow_upward : Icons.arrow_downward),
            onPressed: () => setState(() => _oldestFirst = !_oldestFirst),
          ),
          if (loaded != null)
            PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'note') editSeriesNote(context, ref, _key);
                if (v == 'edit') {
                  final raw = rawDetails.valueOrNull;
                  if (raw != null) {
                    editSeriesInfo(context, ref, _key,
                        siteTitle: raw.title, siteAuthor: raw.author, siteDescription: raw.description);
                  }
                }
                if (v == 'bookmarked') setState(() => _onlyBookmarked = !_onlyBookmarked);
                if (v == 'scanlator') _scanlatorDialog(loaded);
                if (v == 'migrate') context.push(migrateLocation(widget.sourceId, widget.url, loaded.title));
                if (v == 'delete' && source is LocalSource) _deleteLocal(source, loaded);
                if (v == 'share') {
                  DeepLinks.share(
                    title: loaded.title,
                    webUrl: loaded.url,
                    location: sourceMangaLocation(widget.sourceId, widget.url),
                  );
                }
                if (v == 'track') {
                  final progress = ref.read(sourceSeriesProgressProvider(_key));
                  int? local;
                  for (final c in loaded.chapters) {
                    final n = c.number;
                    if (n != null && (progress[c.url]?.done ?? false) && (local == null || n > local)) {
                      local = n.floor();
                    }
                  }
                  showModalBottomSheet<void>(
                    context: context,
                    useRootNavigator: true,
                    showDragHandle: true,
                    isScrollControlled: true,
                    builder: (_) => TrackingSheet(
                      seriesKey: '${widget.sourceId}|${widget.url}',
                      title: loaded.title,
                      novel: false,
                      localProgress: local,
                      chapters: [
                        for (final c in loaded.chapters)
                          (url: c.url, number: c.number ?? parseChapterNumber(c.name), done: progress[c.url]?.done ?? false),
                      ],
                      onMarkRead: (urls) => ref
                          .read(sourceProgressProvider.notifier)
                          .setDoneMany(_key, urls, done: true),
                    ),
                  );
                }
              },
              itemBuilder: (_) => [
                if (source is! LocalSource) PopupMenuItem(value: 'share', child: Text(tr('Bagikan'))),
                PopupMenuItem(value: 'track', child: Text(tr('Tracking'))),
                PopupMenuItem(value: 'note', child: Text(tr('Catatan'))),
                PopupMenuItem(value: 'edit', child: Text(tr('Ubah info'))),
                ToggleMenuItem(
                  value: 'bookmarked',
                  checked: _onlyBookmarked,
                  child: Text(tr('Hanya bab ber-bookmark')),
                ),
                if (groupCounts(loaded.chapters).length >= 2)
                  PopupMenuItem(
                    value: 'scanlator',
                    child: Text(_hiddenGroups.isEmpty
                        ? tr('Filter scanlator')
                        : trp('Filter scanlator ({n} disembunyikan)', {'n': _hiddenGroups.length})),
                  ),
                PopupMenuItem(value: 'migrate', child: Text(tr('Pindah sumber'))),
                if (source is LocalSource) PopupMenuItem(value: 'delete', child: Text(tr('Hapus dari perangkat'))),
              ],
            ),
        ],
      ),
      body: details.when(
        // Coba lagi dari layar error: tampilkan loading (jangan tetap di layar error sampai selesai).
        skipLoadingOnRefresh: !details.hasError,
        loading: () => widget.preview == null
            ? const LoadingView()
            : Column(children: [
                SeriesPreviewHeader(
                  preview: widget.preview!,
                  heroTag: coverHeroTag(widget.sourceId, widget.url),
                  headers: headers,
                ),
                const Expanded(child: LoadingView()),
              ]),
        error: (error, _) => SourceErrorView(
          error: error,
          onRetry: () => ref.invalidate(sourceDetailsProvider(_key)),
          verifyUrl: widget.url,
          reportSource: source == null ? null : (name: source.name, id: source.id, baseUrl: source.baseUrl),
        ),
        data: (manga) {
          final ordered = _oldestFirst ? manga.chapters.reversed.toList() : manga.chapters;
          final byGroup = [for (final c in ordered) if (chapterVisible(c, _hiddenGroups)) c];
          final chapters = _onlyBookmarked ? byGroup.where((c) => bookmarks.contains(c.url)).toList() : byGroup;
          // Tablet / landscape lebar: info seri di kiri, daftar bab di kanan.
          final wide = MediaQuery.sizeOf(context).width >= twoPaneBreakpoint;
          final list = NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: RefreshIndicator(
            onRefresh: () => ref.refresh(sourceDetailsProvider(_key).future),
            child: CustomScrollView(
              slivers: [
                if (!wide) SliverToBoxAdapter(child: _header(context, manga, headers)),
                if (chapters.isEmpty)
                  SliverToBoxAdapter(
                    child: EmptyView(
                      compact: true,
                      title: _onlyBookmarked && ordered.isNotEmpty
                          ? tr('Belum ada bab ber-bookmark')
                          : _hiddenGroups.isNotEmpty && ordered.isNotEmpty
                              ? tr('Semua bab disembunyikan filter scanlator')
                              : tr('Belum ada bab'),
                      // Daftar memang kosong (bukan karena filter): beri jalan keluar.
                      action: ordered.isEmpty
                          ? FilledButton.icon(
                              onPressed: () => ref.invalidate(sourceDetailsProvider(_key)),
                              icon: const Icon(Icons.refresh),
                              label: Text(tr('Coba lagi')),
                            )
                          : null,
                    ),
                  )
                else
                  SliverList.separated(
                    itemCount: chapters.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final chapter = chapters[i];
                      final isLastRead = chapter.url == lastRead?.chapterUrl;
                      final p = progress[chapter.url];
                      final done = p?.done ?? false;
                      final inProgress = p != null && !done && p.total > 0;
                      final subtitle = [
                        if (chapterGroup(chapter) case final g?) g,
                        if (chapter.uploadedAt != null) relativeTime(chapter.uploadedAt!),
                        if (inProgress) trp('Hal. {p}/{total}', {'p': p.page + 1, 'total': p.total}),
                      ].join(' · ');
                      // Bab selesai diredupkan, seperti Mihon.
                      final fade = done && !isLastRead;
                      final bookmarked = bookmarks.contains(chapter.url);
                      return SwipeChapter(
                        id: chapter.url,
                        done: done,
                        onToggleRead: () => _toggleRead(chapter, done),
                        child: ListTile(
                        leading: isLastRead ? const Icon(Icons.play_circle_outline, size: 20) : null,
                        title: Text(
                          chapter.name,
                          style: TextStyle(
                            fontWeight: isLastRead ? FontWeight.w700 : null,
                            color: fade ? Theme.of(context).disabledColor : null,
                          ),
                        ),
                        subtitle: subtitle.isEmpty
                            ? null
                            : Text(
                                subtitle,
                                style: fade ? TextStyle(color: Theme.of(context).disabledColor) : null,
                              ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                spacing: 6,
                          children: [
                            if (bookmarked) const ChapterBookmarkIcon(),
                            if (done) const Icon(Icons.done_all, size: 18),
                            if (source is! LocalSource)
                            _ChapterDownloadButton(
                              sourceId: widget.sourceId,
                              mangaUrl: widget.url,
                              manga: manga,
                              chapter: chapter,
                            ),
                          ],
                        ),
                        onTap: () => _openChapter(chapter.url),
                        onLongPress: () => _chapterActions(chapter, done: done, bookmarked: bookmarked),
                      ),
                      );
                    },
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 88)),
              ],
            ),
            ),
          );
          if (!wide) return list;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 380,
                child: SingleChildScrollView(child: _header(context, manga, headers)),
              ),
              const VerticalDivider(width: 1),
              Expanded(child: list),
            ],
          );
        },
      ),
      floatingActionButton: _hideOnScroll(switch (loaded) {
        final SourceMangaDetails manga when manga.chapters.isNotEmpty => lastRead != null
            ? FloatingActionButton.extended(
                onPressed: () => _openChapter(lastRead.chapterUrl),
                icon: const Icon(Icons.play_arrow),
                // Nama bab panjang dipotong agar tombol tidak melebar ke tepi layar.
                label: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 220),
                  child: Text('${tr('Lanjutkan')} · ${lastRead.chapterName}', overflow: TextOverflow.ellipsis),
                ),
              )
            : FloatingActionButton.extended(
                // Bab terakhir di list situs = bab pertama.
                onPressed: () => _openChapter(manga.chapters.last.url),
                icon: const Icon(Icons.play_arrow),
                label: Text(tr('Mulai baca')),
              ),
        _ => null,
      }),
    );
  }

  Widget _header(BuildContext context, SourceMangaDetails manga, Map<String, String> headers) {
    final theme = Theme.of(context);
    final meta = [
      if (manga.author != null) manga.author!,
      if (manga.artist != null && manga.artist != manga.author) manga.artist!,
      manga.status.label,
      trp('{length} bab', {'length': manga.chapters.length}),
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SourceCover(
                url: manga.thumbnailUrl,
                headers: headers,
                width: 110,
                heroTag: coverHeroTag(widget.sourceId, widget.url),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SelectableText(manga.title, style: theme.textTheme.titleLarge),
                    const SizedBox(height: 8),
                    Text(meta, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
          if (manga.genres.isNotEmpty) ...[
            const SizedBox(height: 12),
            GenreChips(
              genres: manga.genres,
              onTap: (g) => context.push(sourceBrowseLocation(widget.sourceId, genre: g)),
            ),
          ],
          if (manga.description != null) ...[
            const SizedBox(height: 12),
            ExpandableDescription(text: manga.description!, maxLines: 4),
          ],
          SeriesNoteCard(series: _key),
          if (ref.read(sourceProvider(widget.sourceId)) is! LocalSource) _SimilarSeries(sourceId: widget.sourceId, url: widget.url, headers: headers),
        ],
      ),
    );
  }
}

/// "Mirip ini": seri sejenis dari sumber yang sama; dimuat saat dibuka.
class _SimilarSeries extends ConsumerStatefulWidget {
  const _SimilarSeries({required this.sourceId, required this.url, required this.headers});

  final String sourceId;
  final String url;
  final Map<String, String> headers;

  @override
  ConsumerState<_SimilarSeries> createState() => _SimilarSeriesState();
}

class _SimilarSeriesState extends ConsumerState<_SimilarSeries> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.recommend_outlined),
          title: Text(tr('Mirip ini')),
          subtitle: Text(tr('Karya penulis sama & seri sejudul')),
          trailing: Icon(_open ? Icons.expand_less : Icons.expand_more),
          onTap: () => setState(() => _open = !_open),
        ),
        if (_open)
          ref.watch(similarSeriesProvider((sourceId: widget.sourceId, url: widget.url))).when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (_, __) => Padding(padding: const EdgeInsets.all(8), child: Text(tr('Gagal memuat rekomendasi'))),
                data: (items) => items.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(tr('Tidak ada seri mirip ditemukan'), style: theme.textTheme.bodySmall),
                      )
                    : SizedBox(
                        height: 230,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: items.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 12),
                          itemBuilder: (context, i) => SizedBox(
                            width: 120,
                            child: SourceMangaCard(
                              manga: items[i],
                              headers: widget.headers,
                              heroTag: coverHeroTagAt(items, i, widget.sourceId, (m) => m.url),
                              onTap: () => context.push(
                                sourceMangaLocation(widget.sourceId, items[i].url),
                                extra: SeriesPreview(title: items[i].title, coverUrl: items[i].thumbnailUrl),
                              ),
                            ),
                          ),
                        ),
                      ),
              ),
      ],
    );
  }
}

/// Status unduhan satu bab: unduh / progres / terunduh (ketuk untuk hapus).
class _ChapterDownloadButton extends ConsumerWidget {
  const _ChapterDownloadButton({
    required this.sourceId,
    required this.mangaUrl,
    required this.manga,
    required this.chapter,
  });

  final String sourceId;
  final String mangaUrl;
  final SourceMangaDetails manga;
  final SourceChapter chapter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = chapterKey(sourceId, chapter.url);
    final downloaded = ref.watch(downloadIndexProvider.select((i) => i.containsKey(key)));
    final task = ref.watch(downloadTaskProvider(key));
    final queue = ref.read(downloadQueueProvider.notifier);

    if (downloaded) {
      return IconButton(
        tooltip: tr('Hapus unduhan'),
        icon: Icon(Icons.offline_pin, color: Theme.of(context).colorScheme.primary),
        onPressed: () => ref.read(downloadIndexProvider.notifier).remove(key),
      );
    }
    return switch (task?.status) {
      DownloadStatus.queued || DownloadStatus.downloading => IconButton(
          tooltip: tr('Batalkan unduhan'),
          onPressed: () => queue.cancel(key),
          icon: SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator(strokeWidth: 2.5, value: task!.progress),
          ),
        ),
      DownloadStatus.failed => IconButton(
          tooltip: trp('Gagal: {err}. Coba lagi', {'err': task!.error ?? ''}),
          icon: Icon(Icons.error_outline, color: Theme.of(context).colorScheme.error),
          onPressed: () => queue.retry(key),
        ),
      null => IconButton(
          tooltip: tr('Unduh'),
          icon: const Icon(Icons.download_for_offline_outlined),
          onPressed: () => queue.enqueue(
            sourceId: sourceId,
            mangaUrl: mangaUrl,
            manga: manga,
            chapters: [chapter],
          ),
        ),
    };
  }
}
