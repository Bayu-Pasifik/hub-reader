import '../../../core/i18n/strings.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show SystemChrome, SystemUiMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/source_library.dart';
import '../../../sources/models.dart';
import '../../../sources/source.dart';
import '../../../state/bookmarks_provider.dart';
import '../../../state/app_settings_provider.dart';
import '../../../state/core_providers.dart';
import '../../../state/download_ahead.dart';
import '../../../state/download_providers.dart' show downloadIndexProvider, downloadQueueProvider;
import '../../../data/models/download.dart' show chapterKey;
import '../../../sources/scanlator.dart';
import '../../../sources/local/local_source.dart';
import '../../../state/reader_settings_provider.dart';
import '../../../state/source_library_providers.dart';
import '../../../state/source_providers.dart';
import '../../widgets/chapter_picker_sheet.dart';
import '../../widgets/reader_settings_sheet.dart';
import '../../widgets/state_views.dart';
import 'reader_pages.dart';

/// Pembaca komik untuk sumber on-device: mode webtoon (vertikal) atau per
/// halaman (kiri→kanan / kanan→kiri), dengan halaman transisi ke bab berikutnya.
class SourceReaderScreen extends ConsumerStatefulWidget {
  const SourceReaderScreen({
    super.key,
    required this.sourceId,
    required this.mangaUrl,
    required this.chapterUrl,
  });

  final String sourceId;
  final String mangaUrl;
  final String chapterUrl;

  @override
  ConsumerState<SourceReaderScreen> createState() => _SourceReaderScreenState();
}

class _SourceReaderScreenState extends ConsumerState<SourceReaderScreen> {
  late String _chapterUrl = widget.chapterUrl;
  String? _recordedFor;

  /// Catat ke riwayat sekali per bab, setelah detail seri tersedia.
  void _recordHistory(SourceMangaDetails manga, SourceChapter chapter) {
    if (_recordedFor == chapter.url) return;
    _recordedFor = chapter.url;
    final item = SourceLibraryItem.fromDetails(widget.sourceId, widget.mangaUrl, manga);
    // Ditunda ke setelah frame: provider tidak boleh diubah saat build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(sourceHistoryProvider.notifier).record(item, chapter);
    });
  }

  String? _aheadFor;

  /// "Unduh di depan": saat membaca komik favorit, antrekan bab berikutnya
  /// (sekali per bab yang dibuka). Mengikuti filter scanlator dan aturan Wi-Fi
  /// antrean unduhan.
  void _downloadAhead(MangaSource source, SourceMangaDetails manga, List<SourceChapter> chapters, int index) {
    if (_aheadFor == _chapterUrl || source is LocalSource) return;
    _aheadFor = _chapterUrl;
    final count = ref.read(appSettingsProvider).downloadAhead;
    if (count <= 0) return;
    final seriesKey = seriesReaderKey(widget.sourceId, widget.mangaUrl);
    if (!ref.read(sourceFavoritesProvider).any((f) => f.item.key == seriesKey)) return;
    final hidden = ScanlatorFilter.read(ref.read(sharedPreferencesProvider), seriesKey);
    final have = ref.read(downloadIndexProvider);
    final queued = ref.read(downloadQueueProvider).map((t) => t.key).toSet();
    final next = chaptersToDownloadAhead(
      chapters,
      index,
      count: count,
      hiddenGroups: hidden,
      alreadyHave: (c) {
        final key = chapterKey(widget.sourceId, c.url);
        return have.containsKey(key) || queued.contains(key);
      },
    );
    if (next.isEmpty) return;
    // Ditunda ke setelah frame: provider tidak boleh diubah saat build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(downloadQueueProvider.notifier).enqueue(
            sourceId: widget.sourceId,
            mangaUrl: widget.mangaUrl,
            manga: manga,
            chapters: next,
          );
    });
  }

  void _goTo(SourceChapter chapter) => setState(() => _chapterUrl = chapter.url);

  /// Daftar bab: pilih bab lain tanpa keluar dari reader.
  void _showChapterList(List<SourceChapter> chapters, String? title) {
    final series = (sourceId: widget.sourceId, url: widget.mangaUrl);
    final progress = ref.read(sourceSeriesProgressProvider(series));
    final marked = ref.read(seriesBookmarksProvider(series));
    showChapterPickerSheet(
      context,
      subtitle: title,
      currentId: _chapterUrl,
      chapters: [
        for (final c in chapters)
          (id: c.url, title: c.name, read: progress[c.url]?.done ?? false, bookmarked: marked.contains(c.url)),
      ],
      onSelect: (url) {
        final target = chapters.where((c) => c.url == url).firstOrNull;
        if (target != null) _goTo(target);
      },
    );
  }

  /// Layar penuh: sembunyikan app bar, bilah bawah, dan bilah sistem.
  bool _fullscreen = false;

  void _setFullscreen(bool value) {
    if (_fullscreen == value) return;
    setState(() => _fullscreen = value);
    SystemChrome.setEnabledSystemUIMode(value ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final source = ref.watch(sourceProvider(widget.sourceId));
    final details = ref.watch(sourceDetailsProvider((sourceId: widget.sourceId, url: widget.mangaUrl)));
    final seriesKey = seriesReaderKey(widget.sourceId, widget.mangaUrl);
    final reader = ref.watch(effectiveReaderProvider(seriesKey));
    final mode = reader.mode;

    // Daftar situs: terbaru → terlama. "Berikutnya" = indeks lebih kecil.
    final chapters = details.valueOrNull?.chapters ?? const <SourceChapter>[];
    final index = chapters.indexWhere((c) => c.url == _chapterUrl);
    final chapter = index >= 0 ? chapters[index] : SourceChapter(url: _chapterUrl, name: tr('Bab'));
    final next = index > 0 ? chapters[index - 1] : null;
    final prev = index >= 0 && index < chapters.length - 1 ? chapters[index + 1] : null;
    final manga = details.valueOrNull;
    if (manga != null && index >= 0) {
      _recordHistory(manga, chapter);
      if (source != null) _downloadAhead(source, manga, chapters, index);
    }

    return PopScope(
      canPop: !_fullscreen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _setFullscreen(false);
      },
      child: Scaffold(
      appBar: _fullscreen ? null : AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(chapter.name, style: Theme.of(context).textTheme.titleMedium),
            if (manga != null)
              Text(
                manga.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
        ),
        actions: [
          if (chapters.isNotEmpty)
            IconButton(
              tooltip: tr('Daftar bab'),
              icon: const Icon(Icons.format_list_bulleted),
              onPressed: () => _showChapterList(chapters, manga?.title),
            ),
          if (index >= 0)
            Builder(builder: (context) {
              final series = (sourceId: widget.sourceId, url: widget.mangaUrl);
              final marked = ref.watch(seriesBookmarksProvider(series)).contains(chapter.url);
              return IconButton(
                tooltip: marked ? tr('Hapus bookmark') : tr('Bookmark bab ini'),
                icon: Icon(marked ? Icons.bookmark : Icons.bookmark_border),
                onPressed: () => ref.read(chapterBookmarksProvider.notifier).toggle(series, chapter.url),
              );
            }),
          IconButton(
            tooltip: tr('Layar penuh'),
            icon: const Icon(Icons.fullscreen),
            onPressed: () => _setFullscreen(true),
          ),
          IconButton(
            tooltip: tr('Pengaturan baca'),
            icon: const Icon(Icons.tune),
            onPressed: () => showReaderSettingsSheet(context, seriesKey),
          ),
        ],
      ),
      body: source == null
          ? EmptyView(title: tr('Sumber tidak ditemukan'))
          : Stack(children: [
              Positioned.fill(child: ReaderPages(
              // Kunci menyertakan mode: ganti mode = posisi dibaca ulang dari progres.
              key: ValueKey('${chapter.url}|${mode.name}'),
              source: source,
              series: (sourceId: widget.sourceId, url: widget.mangaUrl),
              chapter: chapter,
              next: next,
              mode: mode,
              display: reader.display,
              onNext: next == null ? null : () => _goTo(next),
            )),
              if (_fullscreen)
                Positioned(
                  top: MediaQuery.paddingOf(context).top + 8,
                  right: 12,
                  child: IconButton.filledTonal(
                    tooltip: tr('Keluar layar penuh'),
                    icon: const Icon(Icons.fullscreen_exit),
                    onPressed: () => _setFullscreen(false),
                  ),
                ),
            ]),
      bottomNavigationBar: index < 0 || _fullscreen
          ? null
          : BottomAppBar(
              height: 64,
              child: Row(
                children: [
                  TextButton.icon(
                    onPressed: prev == null ? null : () => _goTo(prev),
                    icon: const Icon(Icons.chevron_left),
                    label: Text(tr('Sebelumnya')),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () => _showChapterList(chapters, manga?.title),
                    icon: const Icon(Icons.format_list_bulleted, size: 18),
                    label: Text(trp('Bab {i}/{n}', {'i': chapters.length - index, 'n': chapters.length})),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: next == null ? null : () => _goTo(next),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [Text(tr('Berikutnya')), const Icon(Icons.chevron_right)],
                    ),
                  ),
                ],
              ),
            ),
      ),
    );
  }
}

