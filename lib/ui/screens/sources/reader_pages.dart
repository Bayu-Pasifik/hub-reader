import '../../haptics.dart';
import '../../theme/neo_brutal.dart';
import 'dart:io';
import '../../../core/i18n/strings.dart';

import 'package:cached_network_image/cached_network_image.dart';
import '../../../core/net/image_cache.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../../core/platform/reader_bridge.dart';
import '../../../sources/models.dart';
import '../../../sources/source.dart';
import '../../../state/core_providers.dart';
import '../../../state/download_providers.dart' show DownloadIndexNotifier, downloadIndexProvider;
import '../../../state/reader_settings_provider.dart';
import '../../../state/reading_stats_provider.dart';
import '../../../state/source_library_providers.dart';
import '../../../state/tracker_providers.dart';
import '../../../state/source_providers.dart';
import '../../widgets/cropped_page_image.dart';
import '../../widgets/retry_scope.dart';
import '../../widgets/source_widgets.dart';
import '../../widgets/state_views.dart';
import '../../widgets/brightness_strip.dart';
import '../../widgets/page_actions.dart';
import '../../widgets/zoomable_page.dart';

/// Halaman-halaman satu bab komik (webtoon / per halaman) beserta kontrolnya.
class ReaderPages extends ConsumerStatefulWidget {
  const ReaderPages({
    super.key,
    required this.source,
    required this.series,
    required this.chapter,
    required this.next,
    required this.mode,
    required this.display,
    required this.onNext,
  });

  final MangaSource source;
  final SourceItemKey series;
  final SourceChapter chapter;
  final SourceChapter? next;
  final ReaderMode mode;
  final ReaderDisplay display;
  final VoidCallback? onNext;

  @override
  ConsumerState<ReaderPages> createState() => _ReaderPagesState();
}

class _ReaderPagesState extends ConsumerState<ReaderPages> with SingleTickerProviderStateMixin {
  final _positions = ItemPositionsListener.create();
  final _offsetController = ScrollOffsetController();
  final _itemController = ItemScrollController();

  /// Petunjuk ketuk-tepi/slider; tampil sekali pada pembukaan reader pertama.
  static const _hintKey = 'reader.hint.v1';
  bool _showHint = false;

  // ---- gulir otomatis (webtoon)
  late final Ticker _ticker = createTicker(_onTick);
  Duration _lastTick = Duration.zero;
  bool _autoScroll = false;
  bool _touching = false;

  /// Menjaga state PageView/list saat filter warna dinyalakan/dimatikan
  /// (pembungkus filter mengubah bentuk tree).
  final _bodyKey = GlobalKey();
  PageController? _pageController;
  int _current = 0;
  int? _saved;
  int _total = 0;
  bool _nextPrecached = false;

  /// Jarak tarik (overscroll) di akhir bab webtoon, untuk lanjut otomatis.
  double _pull = 0;
  static const _pullToNext = 140.0;

  bool _onWebtoonScroll(ScrollNotification n) {
    if (!widget.display.autoNext || widget.onNext == null) return false;
    if (n is OverscrollNotification && n.overscroll > 0 && n.metrics.extentAfter == 0) {
      setState(() => _pull += n.overscroll);
      if (_pull >= _pullToNext) {
        _pull = 0;
        _setPage(_total - 1);
        widget.onNext?.call();
      }
    } else if (n is ScrollEndNotification && _pull > 0) {
      setState(() => _pull = 0);
    }
    return false;
  }

  /// Mulai pra-muat bab berikutnya saat tersisa sekian halaman.
  static const _preloadWithin = 3;

  /// Halaman awal: lanjut dari posisi tersimpan, kecuali bab sudah selesai.
  late final int _initialPage = () {
    final saved = ref.read(sourceSeriesProgressProvider(widget.series))[widget.chapter.url];
    return saved == null || saved.done ? 0 : saved.page;
  }();

  /// Lama membaca untuk statistik.
  late final ReadingSession _session = () {
    final stats = ref.read(readingStatsProvider.notifier);
    return ReadingSession(stats.addReadingTime);
  }();
  late final AppLifecycleListener _lifecycle;

  // Disimpan sejak initState: ref tidak boleh dibaca di dispose().
  late final DownloadIndexNotifier _downloadIndex;

  @override
  void initState() {
    super.initState();
    _downloadIndex = ref.read(downloadIndexProvider.notifier);
    _current = _initialPage;
    final prefs = ref.read(sharedPreferencesProvider);
    if (prefs.getBool(_hintKey) != true) {
      _showHint = true;
      prefs.setBool(_hintKey, true);
      Future<void>.delayed(const Duration(seconds: 5), () {
        if (mounted && _showHint) setState(() => _showHint = false);
      });
    }
    _positions.itemPositions.addListener(_onScroll);
    _session.activity();
    _lifecycle = AppLifecycleListener(onPause: _session.pause, onResume: _session.activity);
    ReaderBridge.setKeepScreenOn(widget.display.keepScreenOn);
    ReaderBridge.setBrightness(widget.display.brightness);
    ReaderBridge.setOrientation(widget.display.orientation);
  }

  @override
  void didUpdateWidget(covariant ReaderPages old) {
    super.didUpdateWidget(old);
    if (old.display.keepScreenOn != widget.display.keepScreenOn) {
      ReaderBridge.setKeepScreenOn(widget.display.keepScreenOn);
    }
    if (old.display.brightness != widget.display.brightness) {
      ReaderBridge.setBrightness(widget.display.brightness);
    }
    if (old.display.orientation != widget.display.orientation) {
      ReaderBridge.setOrientation(widget.display.orientation);
    }
  }

  void _toggleAutoScroll() {
    setState(() => _autoScroll = !_autoScroll);
    if (_autoScroll) {
      _lastTick = Duration.zero;
      _ticker.start();
    } else {
      _ticker.stop();
    }
  }

  void _onTick(Duration elapsed) {
    final dt = (elapsed - _lastTick).inMicroseconds / 1e6;
    _lastTick = elapsed;
    if (_touching || dt <= 0 || dt > 0.5 || _total == 0) return;
    // Kartu transisi (indeks == _total) sudah terlihat penuh: berhenti.
    final atEnd = _positions.itemPositions.value.any((p) => p.index == _total && p.itemTrailingEdge <= 1.001);
    if (atEnd) {
      _toggleAutoScroll();
      return;
    }
    final speed = ref.read(webtoonAutoScrollSpeedProvider);
    try {
      _offsetController.animateScroll(offset: speed * dt, duration: const Duration(milliseconds: 16));
    } on Object {
      // list belum terpasang
    }
  }

  @override
  void dispose() {
    ReaderBridge.setKeepScreenOn(false);
    ReaderBridge.setBrightness(null);
    ReaderBridge.setOrientation(ReaderOrientation.auto);
    _ticker.dispose();
    _lifecycle.dispose();
    _session.pause();
    _positions.itemPositions.removeListener(_onScroll);
    _pageController?.dispose();
    // Hapus unduhan bab yang baru selesai dibaca (setelah reader tertutup
    // agar gambar yang sedang tampil tidak hilang).
    final index = _downloadIndex;
    Future<void>.delayed(const Duration(seconds: 1), index.purgeRead);
    super.dispose();
  }

  /// Simpan posisi; dibandingkan dengan nilai tersimpan terakhir (bukan
  /// _current) supaya bab 1 halaman tetap tercatat selesai.
  void _setPage(int page) {
    _session.activity();
    if (page != _current) setState(() => _current = page);
    if (page == _saved || _total == 0) return;
    _saved = page;
    ref.read(sourceProgressProvider.notifier).update(widget.series, widget.chapter.url, page: page, total: _total);
    // Halaman terakhir: bab selesai, kirim progres ke tracker yang tertaut.
    if (page >= _total - 1) {
      ref.read(trackLinksProvider.notifier).chapterRead(
            '${widget.series.sourceId}|${widget.series.url}',
            widget.chapter.name,
            number: widget.chapter.number,
          );
    }
  }

  void _onScroll() {
    final visible = _positions.itemPositions.value
        // indeks == _total adalah kartu transisi, bukan halaman.
        .where((p) => p.index < _total && p.itemTrailingEdge > 0 && p.itemLeadingEdge < 1);
    if (visible.isEmpty || _total == 0) return;
    final top = visible.map((p) => p.index).reduce((a, b) => a < b ? a : b);
    final bottom = visible.map((p) => p.index).reduce((a, b) => a > b ? a : b);
    _setPage(bottom >= _total - 1 ? _total - 1 : top);
  }

  void _onPageChanged(int index) {
    final spread = _spreadActive;
    // Indeks PageView: halaman biasa, atau spread (dua halaman) di tablet landscape.
    final count = spread ? spreadCount(_total) : _total;
    if (index >= count) {
      // Menggeser melewati halaman terakhir = niat lanjut; bab tetap
      // ditandai selesai lalu pindah ke bab berikutnya.
      _setPage(_total - 1);
      if (widget.display.autoNext) widget.onNext?.call();
      return;
    }
    // Spread dicatat sebagai halaman terakhirnya (supaya bab selesai terdeteksi).
    _setPage(spread ? pagesOfSpread(index, _total).last : index);
  }

  /// Lompat ke halaman [page] (indeks 0): mode per halaman atau webtoon.
  void _jumpToPage(int page) {
    if (_total == 0) return;
    final p = page.clamp(0, _total - 1);
    if (widget.mode.isPaged) {
      final c = _pageController;
      if (c != null && c.hasClients) c.jumpToPage(_spreadActive ? spreadOfPage(p) : p);
    } else if (_itemController.isAttached) {
      _itemController.jumpTo(index: p);
    }
  }

  /// Lembar bawah dengan slider untuk lompat cepat ke halaman tertentu.
  void _showPageSlider() {
    if (_total < 2) return;
    var value = _current.toDouble();
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(trp('Halaman {i} dari {n}', {'i': value.round() + 1, 'n': _total}),
                    style: Theme.of(ctx).textTheme.titleMedium),
                Slider(
                  min: 0,
                  max: (_total - 1).toDouble(),
                  divisions: _total - 1,
                  value: value.clamp(0, (_total - 1).toDouble()),
                  label: '${value.round() + 1}',
                  semanticFormatterCallback: (v) => trp('Halaman {i} dari {n}', {'i': v.round() + 1, 'n': _total}),
                  onChanged: (v) {
                    if (v.round() != value.round()) Haptics.tick();
                    setSheet(() => value = v);
                  },
                  onChangeEnd: (v) => _jumpToPage(v.round()),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Petunjuk satu kali: ketuk tepi untuk pindah halaman, ketuk angka untuk lompat.
  Widget _hintOverlay() => Positioned.fill(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _showHint = false),
          child: ColoredBox(
            color: Colors.black54,
            child: Center(
              child: DecoratedBox(
                decoration: NeoBrutal.box(context, r: 8, offset: const Offset(4, 4)),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(tr('Tips membaca'), style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 8),
                      Text(
                        widget.mode.isPaged
                            ? tr('Ketuk tepi kiri/kanan untuk pindah halaman.')
                            : tr('Gulir ke bawah untuk membaca.'),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 4),
                      Text(tr('Ketuk angka halaman di pojok untuk lompat cepat.'), textAlign: TextAlign.center),
                      const SizedBox(height: 4),
                      Text(tr('Tekan lama gambar untuk simpan atau bagikan.'), textAlign: TextAlign.center),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );

  String _counter(int total) {
    if (!widget.mode.isPaged || !_spreadActive) return '${_current + 1} / $total';
    final pages = pagesOfSpread(spreadOfPage(_current), total);
    if (pages.length < 2) return '${_current + 1} / $total';
    return '${pages.first + 1}-${pages.last + 1} / $total';
  }

  /// True bila layar sedang menampilkan dua halaman berdampingan.
  bool _spreadActive = false;

  /// Controller diganti saat masuk/keluar mode spread (rotasi layar), dengan
  /// posisi dikonversi dari halaman yang sedang dibaca.
  /// Efek perpindahan halaman: [delta] = jarak halaman ini dari yang tampil
  /// (0 = di layar, ±1 = tepat di luar layar).
  Widget _transitioned(PageController controller, int index, Widget child) {
    final style = widget.display.transition;
    // "Hapus animasi" di pengaturan aksesibilitas: tanpa efek perpindahan.
    if (style == PageTransitionStyle.slide || MediaQuery.disableAnimationsOf(context)) return child;
    return AnimatedBuilder(
      animation: controller,
      child: child,
      builder: (context, child) {
        final page = controller.hasClients && controller.position.haveDimensions
            ? (controller.page ?? index.toDouble())
            : index.toDouble();
        final delta = (index - page).clamp(-1.0, 1.0);
        final away = delta.abs();
        switch (style) {
          case PageTransitionStyle.fade:
            return Opacity(opacity: 1 - away, child: child);
          case PageTransitionStyle.zoom:
            return Opacity(
              opacity: 1 - away * 0.6,
              child: Transform.scale(scale: 1 - away * 0.25, child: child),
            );
          case PageTransitionStyle.flip:
            return Transform(
              alignment: delta > 0 ? Alignment.centerLeft : Alignment.centerRight,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0015)
                ..rotateY(delta * 1.1),
              child: child,
            );
          case PageTransitionStyle.slide:
            return child!;
        }
      },
    );
  }

  PageController _controllerFor(bool spread, int total) {
    if (_pageController != null && _spreadActive == spread) return _pageController!;
    final old = _pageController;
    if (old != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }
    final page = _current.clamp(0, total == 0 ? 0 : total - 1);
    _spreadActive = spread;
    return _pageController = PageController(initialPage: spread ? spreadOfPage(page) : page);
  }

  /// Satu spread: dua halaman berdampingan, merapat di tengah (punggung buku).
  /// Mode kanan → kiri: halaman awal di kanan.
  Widget _spreadItem(int spread, List<String> urls, Map<String, String> headers) {
    final pages = pagesOfSpread(spread, urls.length);
    final rtl = widget.mode == ReaderMode.pagedRtl;
    Widget cell(int p, Alignment align, {int flex = 1}) => Expanded(
          flex: flex,
          child: Align(alignment: align, child: _image(urls[p], p, headers, BoxFit.contain)),
        );
    final Widget row;
    if (pages.length == 1) {
      // Sampul / halaman ganjil terakhir: setengah lebar di tengah.
      row = Row(children: [
        const Spacer(),
        cell(pages.first, Alignment.center, flex: 2),
        const Spacer(),
      ]);
    } else {
      // Urutan kiri→kanan di layar: LTR = (a, b); RTL = (b, a).
      final left = rtl ? pages[1] : pages[0];
      final right = rtl ? pages[0] : pages[1];
      row = Row(children: [cell(left, Alignment.centerRight), cell(right, Alignment.centerLeft)]);
    }
    return ZoomablePage(doubleTapZoom: widget.display.doubleTapZoom, child: Center(child: row));
  }

  /// Ketuk sepertiga kiri/kanan layar untuk pindah halaman (mode per halaman).
  void _onTapPaged(TapUpDetails details, double width) {
    final controller = _pageController;
    if (controller == null || !controller.hasClients) return;
    final forward = ref
        .read(tapZonesProvider)
        .resolve(details.localPosition.dx, width, rtl: widget.mode == ReaderMode.pagedRtl);
    if (forward == null) return;
    _turnPage(controller, forward);
  }

  /// Pindah satu halaman (mode per halaman); tanpa animasi bila "Hapus animasi" aktif.
  void _turnPage(PageController controller, bool forward) {
    if (!controller.hasClients) return;
    final duration = MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 200);
    forward
        ? controller.nextPage(duration: duration, curve: Curves.easeOut)
        : controller.previousPage(duration: duration, curve: Curves.easeOut);
  }

  /// Ambil daftar halaman bab berikutnya + simpan 2 gambar pertama ke cache,
  /// supaya pindah bab terasa instan.
  void _preloadNext() {
    final next = widget.next;
    if (next == null || _total == 0 || _current < _total - _preloadWithin) return;
    final pages = ref.watch(sourcePagesProvider((sourceId: widget.source.id, chapter: next)));
    final urls = pages.valueOrNull;
    if (urls == null || _nextPrecached) return;
    _nextPrecached = true;
    final nextHeaders = widget.source.imageHeaders(referer: next.url);
    for (final url in urls.take(2).where((u) => u.startsWith('http'))) {
      precacheImage(CachedNetworkImageProvider(cacheManager: AppImageCache.instance, url, headers: imageHeadersFor(nextHeaders, url)), context).ignore();
    }
  }

  final _precached = <int>{};

  /// Mode per halaman: muat [ReaderDisplay.preload] halaman di depan halaman
  /// yang sedang dibaca ke cache gambar.
  void _preloadAhead(List<String> urls, Map<String, String> headers) {
    final n = widget.display.preload;
    if (n <= 0 || !widget.mode.isPaged) return;
    final from = _spreadActive ? pagesOfSpread(spreadOfPage(_current), urls.length).last : _current;
    final todo = <int>[
      for (var k = 1; k <= n * (_spreadActive ? 2 : 1); k++)
        if (from + k < urls.length && urls[from + k].startsWith('http') && _precached.add(from + k)) from + k,
    ];
    if (todo.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final i in todo) {
        precacheImage(CachedNetworkImageProvider(cacheManager: AppImageCache.instance, urls[i], headers: imageHeadersFor(headers, urls[i])), context).ignore();
      }
    });
  }

  /// Tiap gambar halaman diberi label untuk pembaca layar ("Halaman 3 dari 8").
  Widget _image(String url, int i, Map<String, String> headers, BoxFit fit) => Semantics(
        label: trp('Halaman {i} dari {n}', {'i': i + 1, 'n': _total}),
        image: true,
        child: GestureDetector(
          // Tekan lama: simpan, bagikan, atau jadikan sampul.
          onLongPress: () => showPageActions(
            context,
            ref,
            url: url,
            headers: imageHeadersFor(headers, url),
            page: i,
            chapterName: widget.chapter.name,
            series: widget.series,
          ),
          child: _imageBody(url, i, headers, fit),
        ),
      );

  Widget _imageBody(String url, int i, Map<String, String> headers, BoxFit fit) {
    if (widget.display.cropBorders) {
      final local = !url.startsWith('http');
      return RetryScope(
        builder: (_, retry) => CroppedPageImage(
          cacheKey: url,
          image: local ? FileImage(File(url)) : CachedNetworkImageProvider(cacheManager: AppImageCache.instance, url, headers: imageHeadersFor(headers, url)),
          vertical: widget.mode.isPaged,
          placeholder: (_) => const SizedBox(height: 400, child: LoadingView()),
          error: (_) => RetryPlaceholder(
            height: 200,
            onRetry: retry,
            message: local ? trp('Halaman {i} gagal dibaca dari unduhan', {'i': i + 1}) : trp('Halaman {i} gagal dimuat', {'i': i + 1}),
          ),
        ),
      );
    }
    // Bab yang diunduh: path absolut di penyimpanan aplikasi.
    if (!url.startsWith('http')) {
      return RetryScope(
        builder: (_, retry) => Image.file(
          File(url),
          fit: fit,
          errorBuilder: (_, __, ___) => RetryPlaceholder(
            height: 200,
            onRetry: retry,
            message: trp('Halaman {n} gagal dibaca dari unduhan', {'n': i + 1}),
          ),
        ),
      );
    }
    return RetryScope(
      builder: (_, retry) => CachedNetworkImage(cacheManager: AppImageCache.instance,
        imageUrl: url,
        httpHeaders: imageHeadersFor(headers, url),
        fit: fit,
        placeholder: (_, __) => const SizedBox(
          height: 400,
          child: LoadingView(),
        ),
        errorWidget: (_, __, ___) => RetryPlaceholder(
          height: 200,
          onRetry: retry,
          message: trp('Halaman {n} gagal dimuat', {'n': i + 1}),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final key = (sourceId: widget.source.id, chapter: widget.chapter);
    final pages = ref.watch(sourcePagesProvider(key));
    // Banyak CDN menolak gambar tanpa Referer halaman bab.
    final headers = widget.source.imageHeaders(referer: widget.chapter.url);
    _preloadNext();

    return pages.when(
      // Coba lagi dari layar error: tampilkan loading (jangan tetap di layar error sampai selesai).
      skipLoadingOnRefresh: !pages.hasError,
      loading: () => const LoadingView(),
      error: (error, _) => SourceErrorView(
        error: error,
        onRetry: () => ref.invalidate(sourcePagesProvider(key)),
        verifyUrl: widget.chapter.url,
        reportSource: (name: widget.source.name, id: widget.source.id, baseUrl: widget.source.baseUrl),
      ),
      data: (urls) {
        _total = urls.length;
        _preloadAhead(urls, headers);
        final initial = _initialPage.clamp(0, urls.isEmpty ? 0 : urls.length - 1);
        final transition = ChapterTransition(
          finished: widget.chapter,
          next: widget.next,
          onNext: widget.onNext,
        );

        final Widget body;
        if (widget.mode.isPaged) {
          if (_pageController == null) _current = initial;
          // Dua halaman hanya di layar lebar yang landscape (tablet). Dihitung
          // di sini (bukan di LayoutBuilder) agar penghitung halaman ikut berubah.
          final size = MediaQuery.sizeOf(context);
          final spread = widget.display.spread && size.width >= spreadMinWidth && size.width > size.height;
          final controller = _controllerFor(spread, urls.length);
          final units = spread ? spreadCount(urls.length) : urls.length;
          body = LayoutBuilder(
            builder: (context, constraints) {
              return Semantics(
                // Pembaca layar: ganti halaman tanpa harus menggeser atau mengetuk pinggir.
                customSemanticsActions: {
                  CustomSemanticsAction(label: tr('Halaman berikutnya')): () => _turnPage(controller, widget.mode != ReaderMode.pagedRtl),
                  CustomSemanticsAction(label: tr('Halaman sebelumnya')): () => _turnPage(controller, widget.mode == ReaderMode.pagedRtl),
                },
                child: GestureDetector(
                onTapUp: (d) => _onTapPaged(d, constraints.maxWidth),
                child: PageView.builder(
                  key: ValueKey(spread),
                  controller: controller,
                  reverse: widget.mode == ReaderMode.pagedRtl,
                  // Halaman transisi hanya bila ada bab berikutnya.
                  itemCount: units + (widget.next != null ? 1 : 0),
                  onPageChanged: _onPageChanged,
                  itemBuilder: (_, i) => i >= units
                      ? transition
                      : _transitioned(
                          controller,
                          i,
                          spread
                              ? _spreadItem(i, urls, headers)
                              : ZoomablePage(
                                  doubleTapZoom: widget.display.doubleTapZoom,
                                  child: Center(child: _image(urls[i], i, headers, BoxFit.contain)),
                                ),
                        ),
                ),
                ),
              );
            },
          );
        } else {
          body = Listener(
            // Gulir otomatis jeda selama layar disentuh.
            onPointerDown: (_) => _touching = true,
            onPointerUp: (_) => _touching = false,
            onPointerCancel: (_) => _touching = false,
            child: ZoomablePage(
              doubleTapZoom: widget.display.doubleTapZoom,
              maxScale: 3,
              doubleTapScale: 2,
              child: NotificationListener<ScrollNotification>(
                onNotification: _onWebtoonScroll,
                child: ScrollablePositionedList.builder(
                  scrollOffsetController: _offsetController,
                  itemScrollController: _itemController,
                  itemCount: urls.length + 1,
                  initialScrollIndex: initial,
                  itemPositionsListener: _positions,
                  // Pra-muat beberapa layar ke bawah.
                  minCacheExtent: 2500,
                  itemBuilder: (_, i) => i >= urls.length
                      ? SizedBox(height: 320, child: transition)
                      : _image(urls[i], i, headers, BoxFit.fitWidth),
                ),
              ),
            ),
          );
        }

        return Stack(
          children: [
            Positioned.fill(child: applyReaderFilters(widget.display, KeyedSubtree(key: _bodyKey, child: body))),
            if (widget.display.brightnessGesture)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: BrightnessStrip(
                  brightness: widget.display.brightness,
                  onChanged: ReaderBridge.setBrightness,
                  onCommit: (v) => ref.read(readerDisplayProvider.notifier).set(ref.read(readerDisplayProvider).copyWith(brightness: v)),
                ),
              ),
            if (!widget.mode.isPaged)
              Positioned(
                left: 12,
                bottom: 12,
                child: IconButton.filledTonal(
                  tooltip: _autoScroll ? tr('Hentikan gulir otomatis') : tr('Gulir otomatis'),
                  icon: Icon(_autoScroll ? Icons.pause : Icons.keyboard_double_arrow_down),
                  onPressed: _toggleAutoScroll,
                ),
              ),
            Positioned(
              right: 12,
              bottom: 12,
              // Label di luar IgnorePointer (yang membuang semantik anaknya); liveRegion:
              // pembaca layar mengumumkan halaman baru setiap ganti halaman.
              child: Semantics(
                liveRegion: true,
                button: true,
                label: trp('Halaman {c}', {'c': _counter(urls.length)}),
                onTap: _showPageSlider,
                child: ExcludeSemantics(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _showPageSlider,
                    child: DecoratedBox(
                      decoration: NeoBrutal.box(context, color: Theme.of(context).colorScheme.secondary, r: 4, offset: const Offset(2, 2)),
                      child: Padding(
                        // Area ketuk lebih lega dari tampilan chip.
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        child: Text(
                          _counter(urls.length),
                          style: TextStyle(color: Theme.of(context).colorScheme.onSecondary, fontSize: 12.5, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (_pull > 0)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: LinearProgressIndicator(value: (_pull / _pullToNext).clamp(0.0, 1.0)),
              ),
            if (_showHint) _hintOverlay(),
          ],
        );
      },
    );
  }
}

/// Kartu di akhir bab: "Selesai: X · Berikutnya: Y".
class ChapterTransition extends StatelessWidget {
  const ChapterTransition({super.key, required this.finished, required this.next, required this.onNext});

  final SourceChapter finished;
  final SourceChapter? next;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(tr('Selesai'), style: theme.textTheme.labelLarge),
            Text(finished.name, style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            if (next != null) ...[
              Text(tr('Berikutnya'), style: theme.textTheme.labelLarge),
              Text(next!.name, style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: onNext,
                icon: const Icon(Icons.skip_next),
                label: Text(tr('Lanjut ke bab berikutnya')),
              ),
            ] else
              Text(tr('Ini bab terbaru.'), style: theme.textTheme.bodyMedium),
          ],
        ),
      ),
    );
  }
}
