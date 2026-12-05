import 'dart:async';
import '../../../core/i18n/strings.dart';
import 'dart:math' as math;


import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/platform/reader_bridge.dart';
import '../../../data/models/source_library.dart';
import '../../../novels/local_epub.dart';
import '../../../novels/novel_models.dart';
import '../../../novels/novel_source.dart';
import '../../../novels/novel_tts.dart';
import '../../../state/app_settings_provider.dart';
import '../../../sources/models.dart';
import '../../../state/bookmarks_provider.dart';
import '../../../state/download_providers.dart' show DownloadIndexNotifier, downloadIndexProvider;
import '../../../state/novel_highlights.dart';
import '../../widgets/chapter_picker_sheet.dart';
import '../../widgets/highlight_note_dialog.dart';
import '../../../state/novel_providers.dart';
import '../../../state/reading_stats_provider.dart';
import '../../../state/source_library_providers.dart';
import '../../../state/tracker_providers.dart';
import '../../router.dart';
import '../../widgets/layout.dart';
import '../../widgets/novel_html.dart';
import '../../widgets/source_widgets.dart';
import 'novel_detail_screen.dart';
import 'novel_web_chapter_screen.dart';
import 'novel_reader_sheets.dart';

/// Pembaca novel: teks bab dengan gaya sendiri (ukuran huruf, tema), posisi
/// baca tersimpan per bab, dan pindah bab sebelumnya/berikutnya.
class NovelReaderScreen extends ConsumerStatefulWidget {
  const NovelReaderScreen({
    super.key,
    required this.pluginId,
    required this.novelPath,
    required this.chapterPath,
    this.page = 1,
  });

  final String pluginId;
  final String novelPath;
  final String chapterPath;

  /// Halaman daftar bab tempat bab ini berada (plugin berhalaman).
  final int page;

  @override
  ConsumerState<NovelReaderScreen> createState() => _NovelReaderScreenState();
}

class _NovelReaderScreenState extends ConsumerState<NovelReaderScreen> with SingleTickerProviderStateMixin {
  late String _chapterPath = widget.chapterPath;
  late int _page = widget.page;
  final _scroll = ScrollController();
  bool _chrome = true;
  Timer? _saveTimer;
  String? _restoredFor;
  String? _recordedFor;

  // ---- TTS
  final _tts = NovelTts();

  /// Teks yang sedang dipilih pembaca (untuk sorot / kamus).
  String _selected = '';

  // ---- cari di dalam bab
  bool _searching = false;
  final _searchField = TextEditingController();
  List<ChapterMatch> _matches = const [];
  int _matchIndex = 0;
  List<GlobalKey> _blockKeys = const [];
  List<NovelBlock> _blocks = const [];
  String? _blocksFor;
  int _lastTtsIndex = -1;

  /// Bab berikutnya sedang dimuat untuk dilanjutkan TTS.
  bool _ttsContinue = false;
  List<NovelChapter> _chapters = const [];
  int _totalPages = 1;
  bool _hasNext = false;

  /// Jarak tarik (overscroll) di akhir bab, untuk lanjut otomatis.
  double _pull = 0;
  static const _pullToNext = 140.0;

  // ---- gulir otomatis
  late final Ticker _ticker = createTicker(_onTick);
  Duration _lastTick = Duration.zero;
  bool _autoScroll = false;
  bool _dragging = false;

  /// Bab yang sudah memicu pindah otomatis (cegah pemicu ganda saat memuat).
  String? _advancedFrom;

  SourceItemKey get _libKey => (sourceId: novelLibraryId(widget.pluginId), url: widget.novelPath);

  /// Lama membaca untuk statistik (gulir, auto-scroll, TTS).
  late final ReadingSession _session = () {
    final stats = ref.read(readingStatsProvider.notifier);
    return ReadingSession(stats.addReadingTime);
  }();
  late final AppLifecycleListener _lifecycle;

  // Disimpan sejak initState: ref tidak boleh dibaca di dispose() (simpan progres terakhir, bersihkan unduhan).
  late final SourceProgressNotifier _progressNotifier;
  late final TrackLinksNotifier _trackNotifier;
  late final DownloadIndexNotifier _downloadIndex;

  @override
  void initState() {
    super.initState();
    _progressNotifier = ref.read(sourceProgressProvider.notifier);
    _trackNotifier = ref.read(trackLinksProvider.notifier);
    _downloadIndex = ref.read(downloadIndexProvider.notifier);
    _session.activity();
    _lifecycle = AppLifecycleListener(onPause: _session.pause, onResume: _session.activity);
    _scroll.addListener(_onScroll);
    _tts.addListener(_onTts);
    _tts.onChapterEnd = _onTtsChapterEnd;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _applyPlatform(ref.read(novelReaderSettingsProvider));
  }

  /// Layar tetap menyala & tombol volume sesuai pengaturan.
  void _applyPlatform(NovelReaderSettings s) {
    ReaderBridge.setKeepScreenOn(s.keepScreenOn);
    ReaderBridge.setOrientation(s.orientation);
    ReaderBridge.setVolumeKeys(s.volumeKeys ? _onVolumeKey : null);
  }

  /// Volume turun: satu layar ke bawah (di akhir bab: bab berikutnya).
  /// Volume naik: satu layar ke atas.
  void _onVolumeKey(bool down) {
    if (!mounted || !_scroll.hasClients) return;
    final pos = _scroll.position;
    final step = pos.viewportDimension * 0.85;
    if (down && pos.extentAfter <= 1) {
      if (_hasNext) _step(1, _chapters, _totalPages);
      return;
    }
    final target = (pos.pixels + (down ? step : -step)).clamp(pos.minScrollExtent, pos.maxScrollExtent);
    _scroll.animateTo(target, duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
  }

  bool _fullscreen = false;

  /// Layar penuh: bilah sistem + bilah baca disembunyikan; ketuk teks untuk
  /// memunculkan bilah baca (tombol keluar ada di bilah atas).
  void _setFullscreen(bool value) {
    setState(() {
      _fullscreen = value;
      _chrome = !value;
    });
    SystemChrome.setEnabledSystemUIMode(value ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
  }

  void _toggleAutoScroll() {
    setState(() => _autoScroll = !_autoScroll);
    if (_autoScroll) {
      _lastTick = Duration.zero;
      _ticker.start();
      setState(() => _chrome = false);
    } else {
      _ticker.stop();
    }
  }

  void _onTick(Duration elapsed) {
    final dt = (elapsed - _lastTick).inMicroseconds / 1e6;
    _lastTick = elapsed;
    if (!_scroll.hasClients || _dragging || dt <= 0 || dt > 0.5) return;
    final pos = _scroll.position;
    if (pos.extentAfter <= 0) {
      if (_advancedFrom == _chapterPath) return;
      if (ref.read(novelReaderSettingsProvider).autoNext && _hasNext) {
        _advancedFrom = _chapterPath;
        _step(1, _chapters, _totalPages);
      } else {
        _toggleAutoScroll();
      }
      return;
    }
    final speed = ref.read(novelReaderSettingsProvider).autoScrollSpeed;
    _scroll.jumpTo((pos.pixels + speed * dt).clamp(pos.minScrollExtent, pos.maxScrollExtent));
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _session.pause();
    _saveTimer?.cancel();
    _saveProgress();
    _tts.dispose();
    _ticker.dispose();
    ReaderBridge.setVolumeKeys(null);
    ReaderBridge.setKeepScreenOn(false);
    ReaderBridge.setOrientation(ReaderOrientation.auto);
    _scroll.dispose();
    _searchField.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    final index = _downloadIndex;
    Future<void>.delayed(const Duration(seconds: 1), index.purgeRead);
    super.dispose();
  }

  double get _fraction {
    if (!_scroll.hasClients) return 0;
    final max = _scroll.position.maxScrollExtent;
    if (max <= 0) return 1;
    return (_scroll.offset / max).clamp(0.0, 1.0);
  }

  void _onScroll() {
    _session.activity();
    if (_chrome && _scroll.position.userScrollDirection != ScrollDirection.idle) {
      setState(() => _chrome = false);
    }
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 600), _saveProgress);
  }

  /// Progres disimpan sebagai persen (0–99), total 100; 99 = selesai.
  /// Bab ini selesai: kirim progres ke tracker yang tertaut (sekali per bab).
  String? _trackedFor;
  void _trackRead() {
    if (_trackedFor == _chapterPath) return;
    _trackedFor = _chapterPath;
    final c = _chapters.where((c) => c.path == _chapterPath).firstOrNull;
    final name = c?.name ?? ref.read(sourceLastReadProvider(_libKey))?.chapterName;
    if (name == null) return;
    _trackNotifier.chapterRead('${_libKey.sourceId}|${_libKey.url}', name, number: c?.number);
  }

  void _saveProgress() {
    if (!_scroll.hasClients || _restoredFor != _chapterPath) return;
    final percent = (_fraction * 100).floor().clamp(0, 99);
    if (percent >= 99) _trackRead();
    _progressNotifier.update(_libKey, _chapterPath, page: percent, total: 100);
  }

  void _restorePosition(String path) {
    if (_restoredFor == path) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final p = ref.read(sourceSeriesProgressProvider(_libKey))[path];
      final max = _scroll.position.maxScrollExtent;
      if (p != null && !p.done && p.page > 0 && max > 0) _scroll.jumpTo(max * p.page / 100);
      _restoredFor = path;
    });
  }

  void _record(NovelChapter chapter) {
    if (_recordedFor == chapter.path) return;
    final details = ref.read(novelDetailsProvider((pluginId: widget.pluginId, path: widget.novelPath))).valueOrNull;
    final history = ref.read(sourceLastReadProvider(_libKey));
    final item = details != null
        ? SourceLibraryItem(
            sourceId: novelLibraryId(widget.pluginId),
            url: widget.novelPath,
            title: details.name,
            thumbnailUrl: details.cover,
          )
        : history?.item;
    if (item == null) return;
    _recordedFor = chapter.path;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(sourceHistoryProvider.notifier).record(item, SourceChapter(url: chapter.path, name: chapter.name));
    });
  }

  // ------------------------------------------------------------------ TTS

  void _onTts() {
    _session.activity();
    if (!mounted) return;
    final i = _tts.index;
    setState(() {});
    if (i >= 0 && i != _lastTtsIndex && i < _blockKeys.length) {
      _lastTtsIndex = i;
      final ctx = _blockKeys[i].currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(ctx, alignment: 0.25, duration: const Duration(milliseconds: 300));
      }
    }
    if (i < 0) _lastTtsIndex = -1;
  }

  List<String?> get _ttsTexts => [for (final b in _blocks) b is TextBlock ? b.plain : null];

  /// Blok pertama yang terlihat di layar (titik mulai TTS).
  int _firstVisibleBlock() {
    final top = MediaQuery.paddingOf(context).top + 64;
    for (var i = 0; i < _blockKeys.length; i++) {
      final box = _blockKeys[i].currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.attached) continue;
      final y = box.localToGlobal(Offset.zero).dy;
      if (y + box.size.height > top) return i;
    }
    return 0;
  }

  /// Fallback saat situs menuntut Turnstile: pengguna menyelesaikannya di
  /// WebView, teks bab diambil dari halaman lalu dipakai sebagai isi bab.
  Future<void> _readViaWebView(String site) async {
    final path = _chapterPath;
    final url = Uri.tryParse(path)?.hasScheme == true
        ? path
        : '${site.endsWith('/') ? site : '$site/'}${path.startsWith('/') ? path.substring(1) : path}';
    // Layar WebView tetap terbuka selama pengguna berpindah bab di situs; tiap
    // "Ambil bab" disimpan untuk bab yang cocok dengan alamat halamannya.
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => NovelWebChapterScreen(
          url: url,
          title: tr('Baca lewat WebView'),
          onGrab: (pageUrl, html) async {
            final chapter = _chapterForPage(pageUrl);
            if (chapter == null) return null;
            ref.read(novelWebChapterProvider((pluginId: widget.pluginId, path: chapter.path)).notifier).state = html;
            return chapter.name;
          },
        ),
      ),
    );
    if (!mounted) return;
    // Bab yang sedang dibuka: pakai hasil tangkapan atau coba plugin lagi (cookie baru).
    ref.invalidate(novelChapterProvider((pluginId: widget.pluginId, path: path)));
  }

  /// Bab di daftar yang alamat webnya sama dengan [pageUrl] (abaikan query dan garis miring).
  NovelChapter? _chapterForPage(String pageUrl) {
    String norm(String value) {
      final path = Uri.tryParse(value)?.path ?? value;
      return path.replaceAll(RegExp(r'^/+|/+$'), '');
    }

    // Beberapa situs memakai id berbeda di alamat web dan di path plugin
    // (mis. WTR-LAB: serie-23892 vs novel/24688), jadi bandingkan juga
    // "slug/chapter-N" di ujung alamat.
    String? tail(String path) => RegExp(r'([^/]+/chapter-\d+)$').firstMatch(path)?.group(1);

    final page = norm(pageUrl);
    if (page.isEmpty) return null;
    final pageTail = tail(page);
    for (final c in _chapters) {
      final p = norm(c.path);
      if (p.isEmpty) continue;
      if (page == p || page.endsWith('/$p') || p.endsWith('/$page')) return c;
      if (pageTail != null && pageTail == tail(p)) return c;
    }
    return null;
  }

  Future<void> _startTts({int? from}) async {
    if (_blocks.isEmpty) return;
    final settings = ref.read(novelReaderSettingsProvider);
    final lang = ref.read(novelManifestProvider).valueOrNull?.byId(widget.pluginId)?.lang;
    await _tts.configure(
      rate: settings.ttsRate,
      pitch: settings.ttsPitch,
      language: lang == null ? null : ttsLanguageFor(lang),
    );
    await _tts.start(_ttsTexts, from: from ?? _firstVisibleBlock());
  }

  void _onTtsChapterEnd() {
    if (!mounted) return;
    if (ref.read(novelReaderSettingsProvider).ttsAutoNext && _hasNext) {
      _ttsContinue = true;
      _step(1, _chapters, _totalPages);
    }
  }

  // ------------------------------------------------ cari di dalam bab

  void _openSearch() {
    setState(() => _searching = true);
  }

  void _closeSearch() {
    if (!_searching && _matches.isEmpty && _searchField.text.isEmpty) return;
    _searchField.clear();
    if (mounted) {
      setState(() {
        _searching = false;
        _matches = const [];
        _matchIndex = 0;
      });
    }
  }

  void _runSearch(String query) {
    final found = searchBlocks(_blocks, query);
    setState(() {
      _matches = found;
      _matchIndex = 0;
    });
    if (found.isNotEmpty) _scrollToMatch();
  }

  /// Pindah ke hasil berikutnya (+1) / sebelumnya (-1), berputar di ujung.
  void _stepMatch(int delta) {
    if (_matches.isEmpty) return;
    // % di Dart selalu non-negatif, jadi mundur dari hasil pertama berputar ke terakhir.
    setState(() => _matchIndex = (_matchIndex + delta) % _matches.length);
    _scrollToMatch();
  }

  void _scrollToMatch() {
    if (_matches.isEmpty) return;
    final block = _matches[_matchIndex.clamp(0, _matches.length - 1)].block;
    if (block < 0 || block >= _blockKeys.length) return;
    // Ditunda ke setelah frame: tanda baru harus sudah tergambar.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _blockKeys[block].currentContext;
      if (!mounted || ctx == null) return;
      Scrollable.ensureVisible(ctx, alignment: 0.3, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    });
  }

  /// Tanda pencarian untuk blok ke-[block].
  List<SearchMark> _marksFor(int block) {
    if (_matches.isEmpty) return const [];
    final marks = <SearchMark>[];
    for (var i = 0; i < _matches.length; i++) {
      final m = _matches[i];
      if (m.block == block) marks.add((start: m.start, end: m.end, current: i == _matchIndex));
    }
    return marks;
  }

  Widget _searchBar(BuildContext context, ColorScheme scheme) {
    final hasQuery = _searchField.text.trim().isNotEmpty;
    final count = _matches.isEmpty
        ? (hasQuery ? tr('Tidak ada') : '')
        : '${_matchIndex + 1}/${_matches.length}${_matches.length >= maxChapterMatches ? '+' : ''}';
    return Material(
      color: scheme.surfaceContainer,
      elevation: 3,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
          child: Row(
            children: [
              IconButton(tooltip: tr('Tutup pencarian'), icon: const Icon(Icons.close), onPressed: _closeSearch),
              Expanded(
                child: TextField(
                  controller: _searchField,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: tr('Cari di bab ini'),
                    border: InputBorder.none,
                    suffixText: count,
                  ),
                  onChanged: _runSearch,
                  onSubmitted: (_) => _stepMatch(1),
                ),
              ),
              IconButton(
                tooltip: tr('Hasil sebelumnya'),
                icon: const Icon(Icons.keyboard_arrow_up),
                onPressed: _matches.length > 1 ? () => _stepMatch(-1) : null,
              ),
              IconButton(
                tooltip: tr('Hasil berikutnya'),
                icon: const Icon(Icons.keyboard_arrow_down),
                onPressed: _matches.length > 1 ? () => _stepMatch(1) : null,
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _goTo(NovelChapter chapter, int page) {
    _closeSearch();
    if (!_ttsContinue) _tts.stop();
    _saveProgress();
    saveNovelLastPage(ref, widget.pluginId, widget.novelPath, page);
    setState(() {
      _chapterPath = chapter.path;
      _page = page;
      _restoredFor = null;
      _chrome = true;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  /// Daftar bab (halaman daftar saat ini): pilih bab lain tanpa keluar reader.
  void _showChapterList(List<NovelChapter> chapters, String? title) {
    final progress = ref.read(sourceSeriesProgressProvider(_libKey));
    final marked = ref.read(seriesBookmarksProvider(_libKey));
    showChapterPickerSheet(
      context,
      subtitle: title,
      currentId: _chapterPath,
      chapters: [
        for (final c in chapters)
          (id: c.path, title: c.name, read: progress[c.path]?.done ?? false, bookmarked: marked.contains(c.path)),
      ],
      onSelect: (path) {
        final target = chapters.where((c) => c.path == path).firstOrNull;
        if (target != null) _goTo(target, _page);
      },
    );
  }

  /// Tarik melewati akhir bab: pindah ke bab berikutnya.
  bool _onScrollNotification(ScrollNotification n) {
    // Gulir otomatis berhenti sejenak selama layar disentuh.
    if (n is ScrollStartNotification && n.dragDetails != null) _dragging = true;
    if (n is ScrollEndNotification) _dragging = false;
    if (!ref.read(novelReaderSettingsProvider).autoNext || !_hasNext) return false;
    if (n is OverscrollNotification && n.overscroll > 0 && n.metrics.extentAfter == 0) {
      setState(() => _pull += n.overscroll);
      if (_pull >= _pullToNext) {
        _pull = 0;
        _step(1, _chapters, _totalPages);
      }
    } else if (n is ScrollEndNotification && _pull > 0) {
      setState(() => _pull = 0);
    }
    return false;
  }

  /// Bab sebelum/sesudah dalam urutan plugin (lama → baru), lintas halaman.
  Future<void> _step(int delta, List<NovelChapter> chapters, int totalPages) async {
    // Maju ke bab berikutnya = bab ini selesai dibaca.
    if (delta > 0 && !ref.read(appSettingsProvider).incognito) {
      ref.read(sourceProgressProvider.notifier).setDone(_libKey, _chapterPath, done: true);
      _trackRead();
    }
    final i = chapters.indexWhere((c) => c.path == _chapterPath);
    final j = i + delta;
    if (i >= 0 && j >= 0 && j < chapters.length) return _goTo(chapters[j], _page);
    final targetPage = _page + delta;
    if (targetPage < 1 || targetPage > totalPages) return;
    try {
      final list = await ref.read(
        novelChapterPageProvider((pluginId: widget.pluginId, path: widget.novelPath, page: targetPage)).future,
      );
      if (list.isEmpty || !mounted) return;
      _goTo(delta > 0 ? list.first : list.last, targetPage);
    } catch (_) {
      // tombol cukup tidak melakukan apa-apa
    }
  }

  Color _bg(NovelReaderTheme t, ColorScheme scheme) => switch (t) {
        NovelReaderTheme.system => scheme.surface,
        NovelReaderTheme.light => const Color(0xFFFFFFFF),
        NovelReaderTheme.sepia => const Color(0xFFF4ECD8),
        NovelReaderTheme.dark => const Color(0xFF1E1F22),
        NovelReaderTheme.black => const Color(0xFF000000),
      };

  Color _fg(NovelReaderTheme t, ColorScheme scheme) => switch (t) {
        NovelReaderTheme.system => scheme.onSurface,
        NovelReaderTheme.light => const Color(0xFF1B1B1B),
        NovelReaderTheme.sepia => const Color(0xFF5B4636),
        NovelReaderTheme.dark => const Color(0xFFD7D7D7),
        NovelReaderTheme.black => const Color(0xFFBDBDBD),
      };

  /// Menu pilih-teks: bawaan + sorot, hapus sorot, dan kamus/terjemah.
  Widget _selectionMenu(BuildContext context, SelectableRegionState state) {
    final key = highlightKey(widget.pluginId, _chapterPath);
    final highlights = ref.read(novelHighlightsProvider)[key] ?? const [];
    final text = _selected.trim();
    final alreadyHighlighted = text.isNotEmpty && highlights.any((h) => h == text || text.contains(h));
    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: state.contextMenuAnchors,
      buttonItems: [
        ...state.contextMenuButtonItems,
        if (text.isNotEmpty)
          ContextMenuButtonItem(
            label: alreadyHighlighted ? tr('Hapus sorot') : tr('Sorot'),
            onPressed: () {
              final n = ref.read(novelHighlightsProvider.notifier);
              if (alreadyHighlighted) {
                n.remove(key, text);
                ref.read(novelHighlightNotesProvider.notifier).removeFor(key, text);
              } else {
                n.add(key, text);
              }
              state.hideToolbar();
              state.clearSelection();
            },
          ),
        if (text.isNotEmpty)
          ContextMenuButtonItem(
            label: tr('Catatan'),
            onPressed: () {
              state.hideToolbar();
              state.clearSelection();
              _editNote(key, text);
            },
          ),
        if (text.isNotEmpty)
          ContextMenuButtonItem(
            label: tr('Kamus'),
            onPressed: () {
              state.hideToolbar();
              _showLookup(text);
            },
          ),
      ],
    );
  }

  /// Tambah/ubah catatan pada teks terpilih; teks otomatis disorot bila belum.
  Future<void> _editNote(String key, String text) async {
    final highlights = ref.read(novelHighlightsProvider)[key] ?? const <String>[];
    final target = matchingHighlight(highlights, text) ?? text.trim();
    final notes = ref.read(novelHighlightNotesProvider.notifier);
    final result = await askHighlightNote(context, quote: target, initial: notes.noteFor(key, target) ?? '');
    if (result == null) return;
    if (result.trim().isNotEmpty) await ref.read(novelHighlightsProvider.notifier).add(key, target);
    await notes.set(key, target, result);
  }

  Future<void> _showLookup(String text) async {
    if (!ref.read(appSettingsProvider).lookupConsent) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(tr('Kirim teks ke layanan online?')),
          content: Text(tr(
              'Kamus & terjemah mengirim teks yang kamu pilih ke layanan web pihak ketiga (MyMemory dan dictionaryapi.dev). Teks bab itu keluar dari perangkat. Bisa dicabut kapan saja di Pengaturan.')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Batal'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Izinkan'))),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      await ref.read(appSettingsProvider.notifier).update((s) => s.copyWith(lookupConsent: true));
      if (!mounted) return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => LookupSheet(text: text),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(novelReaderSettingsProvider);
    ref.listen(novelReaderSettingsProvider, (prev, next) {
      if (prev?.volumeKeys != next.volumeKeys || prev?.keepScreenOn != next.keepScreenOn || prev?.orientation != next.orientation) _applyPlatform(next);
    });
    final source = ref.watch(novelSourceProvider(widget.pluginId)).valueOrNull;
    final details = ref.watch(novelDetailsProvider((pluginId: widget.pluginId, path: widget.novelPath)));
    final chaptersAsync =
        ref.watch(novelChapterPageProvider((pluginId: widget.pluginId, path: widget.novelPath, page: _page)));
    final chapters = chaptersAsync.valueOrNull ?? const <NovelChapter>[];
    final totalPages = details.valueOrNull?.totalPages ?? 1;
    _chapters = chapters;
    _totalPages = totalPages;
    final content = ref.watch(novelChapterProvider((pluginId: widget.pluginId, path: _chapterPath)));
    final scheme = Theme.of(context).colorScheme;
    final bg = settings.customBg != null ? Color(settings.customBg!) : _bg(settings.theme, scheme);
    final fg = settings.customFg != null ? Color(settings.customFg!) : _fg(settings.theme, scheme);
    final customFamily = ref.watch(novelCustomFontProvider(settings.customFontPath)).valueOrNull;

    final index = chapters.indexWhere((c) => c.path == _chapterPath);
    final chapter = index >= 0
        ? chapters[index]
        : NovelChapter(path: _chapterPath, name: ref.read(sourceLastReadProvider(_libKey))?.chapterName ?? tr('Bab'));
    if (chaptersAsync.hasValue) _record(chapter);
    final hasPrev = index > 0 || (index == 0 && _page > 1);
    final hasNext = (index >= 0 && index < chapters.length - 1) || (index == chapters.length - 1 && _page < totalPages);
    _hasNext = hasNext;

    // Prefetch bab berikutnya agar pindah bab terasa instan.
    if (index >= 0 && index < chapters.length - 1 && content.hasValue) {
      ref.listen(novelChapterProvider((pluginId: widget.pluginId, path: chapters[index + 1].path)), (_, __) {});
    }

    final textStyle = TextStyle(
      fontSize: settings.fontSize,
      height: settings.lineHeight,
      color: fg,
      fontFamily: customFamily ?? settings.font.family,
      fontWeight: settings.bold ? FontWeight.w700 : null,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: ThemeData.estimateBrightnessForColor(bg) == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: bg,
        body: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () => setState(() => _chrome = !_chrome),
                child: content.when(
                  // Coba lagi dari layar error: tampilkan loading (jangan tetap di layar error sampai selesai).
                  skipLoadingOnRefresh: !content.hasError,
                  loading: () => Center(child: CircularProgressIndicator(color: fg)),
                  error: (e, _) => SafeArea(
                    child: Center(
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SourceErrorView(
                              compact: true,
                              error: novelError(e, site: source?.site),
                              verifyUrl: source?.site,
                              reportSource: novelReportTarget(source),
                              onRetry: () => ref
                                  .invalidate(novelChapterProvider((pluginId: widget.pluginId, path: _chapterPath))),
                            ),
                            if (source != null && '$e'.toLowerCase().contains('turnstile'))
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: FilledButton.icon(
                                  onPressed: () => _readViaWebView(source.site),
                                  icon: const Icon(Icons.public),
                                  label: Text(tr('Baca lewat WebView')),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  data: (html) {
                    if (_blocksFor != _chapterPath || _blocks.isEmpty && html.isNotEmpty) {
                      _blocks = parseNovelHtml(html, baseUrl: source == null ? null : Uri.tryParse(source.site));
                      _blockKeys = List.generate(_blocks.length, (_) => GlobalKey());
                      _blocksFor = _chapterPath;
                      if (_ttsContinue) {
                        _ttsContinue = false;
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted) _startTts(from: 0);
                        });
                      }
                    }
                    final blocks = _blocks;
                    final ttsIndex = _tts.index;
                    _restorePosition(_chapterPath);
                    // Layar lebar: batasi panjang baris; area kosong tetap bisa digulir.
                    final side = math.max(
                      settings.padding,
                      (MediaQuery.sizeOf(context).width - readableTextWidth) / 2,
                    );
                    return NotificationListener<ScrollNotification>(
                      onNotification: _onScrollNotification,
                      child: SingleChildScrollView(
                        controller: _scroll,
                        physics: const AlwaysScrollableScrollPhysics(parent: ClampingScrollPhysics()),
                        padding: EdgeInsets.fromLTRB(
                          side,
                          MediaQuery.paddingOf(context).top + 64,
                          side,
                          MediaQuery.paddingOf(context).bottom + 32,
                        ),
                        child: SelectionArea(
                          onSelectionChanged: (c) => _selected = c?.plainText ?? '',
                          contextMenuBuilder: _selectionMenu,
                          child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Banyak situs sudah menulis judul bab di isi bab;
                            // judul dari daftar bab hanya ditampilkan bila beda.
                            if (!startsWithTitle(blocks, chapter.name))
                              Padding(
                                padding: EdgeInsets.only(bottom: settings.fontSize * 1.2),
                                child: Text(
                                  chapter.name,
                                  style: textStyle.copyWith(
                                      fontSize: settings.fontSize * 1.3, fontWeight: FontWeight.w700),
                                ),
                              ),
                            if (blocks.isEmpty)
                              Text(tr('(Bab ini kosong)'), style: textStyle)
                            else
                              for (var i = 0; i < blocks.length; i++)
                                Container(
                                  key: _blockKeys[i],
                                  decoration: i == ttsIndex
                                      ? BoxDecoration(
                                          color: scheme.primary.withValues(alpha: 0.14),
                                          borderRadius: BorderRadius.circular(6),
                                        )
                                      : null,
                                  child: NovelBlockView(
                                    block: blocks[i],
                                    style: textStyle,
                                    paragraphSpacing: settings.paragraphSpacing,
                                    align: switch (settings.align) {
                                      NovelAlign.start => TextAlign.start,
                                      NovelAlign.justify => TextAlign.justify,
                                      NovelAlign.center => TextAlign.center,
                                      NovelAlign.end => TextAlign.end,
                                    },
                                    imageHeaders: source?.imageHeaders ?? const {},
                                    highlights: ref.watch(novelHighlightsProvider)[highlightKey(widget.pluginId, _chapterPath)] ??
                                        const [],
                                    searchMarks: _marksFor(i),
                                  ),
                                ),
                            const SizedBox(height: 24),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: hasPrev ? () => _step(-1, chapters, totalPages) : null,
                                    icon: const Icon(Icons.chevron_left),
                                    label: Text(tr('Sebelumnya')),
                                    style: OutlinedButton.styleFrom(foregroundColor: fg),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: FilledButton.icon(
                                    onPressed: hasNext ? () => _step(1, chapters, totalPages) : null,
                                    icon: const Icon(Icons.chevron_right),
                                    label: Text(tr('Berikutnya')),
                                  ),
                                ),
                              ],
                            ),
                            if (settings.autoNext && hasNext) ...[
                              const SizedBox(height: 16),
                              LinearProgressIndicator(value: (_pull / _pullToNext).clamp(0.0, 1.0), color: fg),
                              const SizedBox(height: 8),
                              Text(
                                tr('Tarik terus ke atas untuk lanjut ke bab berikutnya'),
                                textAlign: TextAlign.center,
                                style: textStyle.copyWith(fontSize: 13, color: fg.withValues(alpha: 0.6)),
                              ),
                              const SizedBox(height: 24),
                            ],
                          ],
                        ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            // Bilah atas
            AnimatedPositioned(
              duration: const Duration(milliseconds: 180),
              top: _chrome ? 0 : -400,
              left: 0,
              right: 0,
              child: Material(
                color: scheme.surfaceContainer,
                elevation: 2,
                child: SafeArea(
                  bottom: false,
                  child: Builder(builder: (context) {
                    final actions = <Widget>[
                        if (widget.pluginId != LocalNovelSource.pluginId)
                        IconButton(
                          tooltip: tr('Buka di WebView'),
                          icon: const Icon(Icons.public),
                          onPressed: source == null
                              ? null
                              : () async {
                                  final url = await source.webUrl(_chapterPath, isNovel: false);
                                  if (!context.mounted) return;
                                  final ok = await context.push<bool>(sourceWebViewLocation(url, storagePluginId: source.webStorageUtilized ? source.id : null));
                                  if (ok == true) {
                                    ref.invalidate(
                                        novelChapterProvider((pluginId: widget.pluginId, path: _chapterPath)));
                                  }
                                },
                        ),
                        IconButton(
                          tooltip: ref.watch(seriesBookmarksProvider(_libKey)).contains(_chapterPath)
                              ? tr('Hapus bookmark')
                              : tr('Bookmark bab ini'),
                          icon: Icon(ref.watch(seriesBookmarksProvider(_libKey)).contains(_chapterPath)
                              ? Icons.bookmark
                              : Icons.bookmark_border),
                          onPressed: () => ref.read(chapterBookmarksProvider.notifier).toggle(_libKey, _chapterPath),
                        ),
                        IconButton(
                          tooltip: tr('Cari di bab'),
                          icon: const Icon(Icons.search),
                          onPressed: content.hasValue && _blocks.isNotEmpty ? _openSearch : null,
                        ),
                        IconButton(
                          tooltip: tr('Bacakan (TTS)'),
                          icon: Icon(_tts.active ? Icons.stop_circle_outlined : Icons.headphones),
                          onPressed: content.hasValue ? () => _tts.active ? _tts.stop() : _startTts() : null,
                        ),
                        IconButton(
                          tooltip: _autoScroll ? tr('Hentikan gulir otomatis') : tr('Gulir otomatis'),
                          icon: Icon(_autoScroll ? Icons.pause_circle_outline : Icons.keyboard_double_arrow_down),
                          onPressed: content.hasValue ? _toggleAutoScroll : null,
                        ),
                        IconButton(
                          tooltip: _fullscreen ? tr('Keluar layar penuh') : tr('Layar penuh'),
                          icon: Icon(_fullscreen ? Icons.fullscreen_exit : Icons.fullscreen),
                          onPressed: () => _setFullscreen(!_fullscreen),
                        ),
                        IconButton(
                          tooltip: tr('Tampilan'),
                          icon: const Icon(Icons.text_fields),
                          onPressed: () => showModalBottomSheet<void>(
                            context: context,
                            showDragHandle: true,
                            isScrollControlled: true,
                            builder: (_) => const NovelReaderSettingsSheet(),
                          ),
                        ),
                      ];
                    // Font sistem besar: tombol aksi pindah ke baris sendiri supaya judul tidak terpotong.
                    // Layar sempit (ponsel) juga begitu: 7 ikon + judul tidak muat satu baris,
                    // ListTile gagal layout dan seluruh layar baca berhenti menerima ketukan di debug.
                    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3 || MediaQuery.sizeOf(context).width < 560;
                    final tile = ListTile(
                    leading: IconButton(
                      tooltip: tr('Kembali'),
                      icon: const Icon(Icons.arrow_back),
                      onPressed: () => context.pop(),
                    ),
                    title: Text(chapter.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                      details.valueOrNull?.name ?? source?.name ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: large ? null : Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: actions),
                    );
                    return large
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [tile, Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: actions)],
                          )
                        : tile;
                  }),
                ),
              ),
            ),
            // Bilah pencarian: di atas bilah atas, dan tetap tampil walau bilah lain disembunyikan.
            if (_searching) Positioned(top: 0, left: 0, right: 0, child: _searchBar(context, scheme)),
            // Bilah bawah
            AnimatedPositioned(
              duration: const Duration(milliseconds: 180),
              bottom: _chrome ? 0 : -400,
              left: 0,
              right: 0,
              child: Material(
                color: scheme.surfaceContainer,
                elevation: 2,
                child: SafeArea(
                  top: false,
                  child: _tts.active
                      ? _ttsBar(context)
                      : Row(
                          children: [
                            IconButton(
                              tooltip: tr('Bab sebelumnya'),
                              onPressed: hasPrev ? () => _step(-1, chapters, totalPages) : null,
                              icon: const Icon(Icons.skip_previous),
                            ),
                            Expanded(
                              child: TextButton.icon(
                                onPressed: chapters.isEmpty ? null : () => _showChapterList(chapters, details.valueOrNull?.name),
                                icon: const Icon(Icons.format_list_bulleted, size: 18),
                                label: Text(
                                  index >= 0
                                      ? trp('Bab {n} dari {total}', {'n': index + 1, 'total': chapters.length}) + (totalPages > 1 ? ' · ${trp('hal. {p}/{total}', {'p': _page, 'total': totalPages})}' : '')
                                      : tr('Daftar bab'),
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: tr('Bab berikutnya'),
                              onPressed: hasNext ? () => _step(1, chapters, totalPages) : null,
                              icon: const Icon(Icons.skip_next),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

extension on _NovelReaderScreenState {
  Widget _ttsBar(BuildContext context) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          IconButton(
              tooltip: tr('Paragraf sebelumnya'), icon: const Icon(Icons.fast_rewind), onPressed: () => _tts.skip(-1)),
          IconButton.filled(
            tooltip: _tts.playing ? tr('Jeda') : 'Lanjutkan',
            iconSize: 32,
            icon: Icon(_tts.playing ? Icons.pause : Icons.play_arrow),
            onPressed: () => _tts.playing ? _tts.pause() : _tts.resume(),
          ),
          IconButton(
              tooltip: tr('Paragraf berikutnya'), icon: const Icon(Icons.fast_forward), onPressed: () => _tts.skip(1)),
          PopupMenuButton<int>(
            tooltip: tr('Timer tidur'),
            icon: Icon(_tts.sleepActive ? Icons.bedtime : Icons.bedtime_outlined),
            onSelected: (m) {
              if (m == 0) {
                _tts.setSleep();
              } else if (m == -1) {
                _tts.setSleep(atChapterEnd: true);
              } else {
                _tts.setSleep(after: Duration(minutes: m));
              }
            },
            itemBuilder: (_) => [
              for (final m in const [15, 30, 45, 60]) PopupMenuItem(value: m, child: Text('$m ${tr('menit')}')),
              PopupMenuItem(value: -1, child: Text(tr('Akhir bab ini'))),
              if (_tts.sleepActive) PopupMenuItem(value: 0, child: Text(tr('Matikan timer'))),
            ],
          ),
          IconButton(tooltip: tr('Berhenti'), icon: const Icon(Icons.stop), onPressed: _tts.stop),
        ],
      );
}
