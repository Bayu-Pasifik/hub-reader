import 'dart:io';

import 'package:material_ui/material_ui.dart';
import '../../core/net/image_cache.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/net/doh.dart';
import '../../core/net/proxy.dart';
import '../../data/local/download_store.dart';
import '../../state/app_settings_provider.dart';
import '../../state/browse_layout_provider.dart';
import '../../state/app_update_provider.dart';
import '../../state/core_providers.dart';
import '../../state/download_providers.dart';
import '../../state/novel_providers.dart';
import '../../state/source_providers.dart';
import '../../state/source_settings_provider.dart';
import '../../state/tracker_providers.dart';
import 'tracker_screens.dart';
import '../widgets/app_update_ui.dart';
import '../widgets/app_lock.dart';
import '../widgets/browse_layout.dart';
import '../../core/i18n/strings.dart';
import '../../state/download_ahead.dart';

/// Ukuran folder (byte), 0 bila tidak ada.
Future<int> _dirSize(Directory dir) async {
  var total = 0;
  try {
    if (!await dir.exists()) return 0;
    await for (final e in dir.list(recursive: true, followLinks: false)) {
      if (e is File) total += await e.length();
    }
  } catch (_) {
    // folder berubah saat dihitung
  }
  return total;
}

String _size(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  if (bytes < 1024 * 1024 * 1024) return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  return '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
}

typedef _CacheSizes = ({int images, int api, int plugins, int downloads});

/// Pengaturan aplikasi: tampilan, privasi & keamanan, penyimpanan.
class AppSettingsScreen extends ConsumerStatefulWidget {
  const AppSettingsScreen({super.key});

  @override
  ConsumerState<AppSettingsScreen> createState() => _AppSettingsScreenState();
}

class _AppSettingsScreenState extends ConsumerState<AppSettingsScreen> {
  static IconData _layoutIcon(BrowseLayout l) =>
      l.display.isSingleColumn ? Icons.view_list_outlined : Icons.grid_view_outlined;

  static String _layoutSummary(BrowseLayout l) =>
      l.display.isSingleColumn || l.columns == 0 ? l.display.label : '${l.display.label} · ${l.columns} ${tr('kolom')}';

  _CacheSizes? _sizes;

  /// Bagian yang sedang terbuka (bertahan selama layar hidup).
  final _open = <String>{'Tampilan'};

  final _searchController = TextEditingController();
  bool _searching = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _measure();
  }

  Future<Directory> _imagesDir() async =>
      Directory('${(await getTemporaryDirectory()).path}${Platform.pathSeparator}${AppImageCache.key}');
  Future<Directory> _apiDir() async =>
      Directory('${(await getApplicationCacheDirectory()).path}${Platform.pathSeparator}api_cache');
  Future<Directory> _pluginsDir() async => Directory(
        '${(await getApplicationSupportDirectory()).path}${Platform.pathSeparator}lnreader${Platform.pathSeparator}plugins',
      );

  Future<void> _measure() async {
    final sizes = (
      images: await _dirSize(await _imagesDir()),
      api: await _dirSize(await _apiDir()),
      plugins: await _dirSize(await _pluginsDir()),
      downloads: await _dirSize(ref.read(downloadStoreProvider).root),
    );
    if (mounted) setState(() => _sizes = sizes);
  }

  void _snack(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  static String _locationLabel(DownloadLocationKind kind) => switch (kind) {
        DownloadLocationKind.internal => tr('Penyimpanan internal (privat)'),
        DownloadLocationKind.shared => tr('Memori bersama (Android/data, bisa diakses lewat USB)'),
        DownloadLocationKind.sdCard => tr('Kartu SD'),
      };

  /// Pilih folder unduhan lalu pindahkan semua unduhan ke sana.
  Future<void> _pickDownloadLocation() async {
    final store = ref.read(downloadStoreProvider);
    if (ref.read(downloadQueueProvider).isNotEmpty) {
      _snack(tr('Tunggu antrean unduhan selesai sebelum memindahkan.'));
      return;
    }
    final options = await DownloadStore.locations();
    if (!mounted) return;
    final current = store.root.absolute.path;
    final picked = await showDialog<DownloadLocation>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(tr('Lokasi unduhan')),
        children: [
          for (final o in options)
            ListTile(
              leading: Icon(o.directory.absolute.path == current ? Icons.radio_button_checked : Icons.radio_button_off),
              title: Text(_locationLabel(o.kind)),
              subtitle: Text(o.directory.path, style: const TextStyle(fontSize: 11)),
              onTap: () => Navigator.pop(context, o),
            ),
        ],
      ),
    );
    if (picked == null || picked.directory.absolute.path == current || !mounted) return;
    final progress = ValueNotifier<(int, int)>((0, 0));
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: Text(tr('Memindahkan unduhan…')),
          content: ValueListenableBuilder<(int, int)>(
            valueListenable: progress,
            builder: (_, p, __) => Column(mainAxisSize: MainAxisSize.min, children: [
              LinearProgressIndicator(value: p.$2 == 0 ? null : p.$1 / p.$2),
              const SizedBox(height: 8),
              Text(p.$2 == 0 ? '' : '${p.$1} / ${p.$2}'),
            ]),
          ),
        ),
      ),
    );
    String? error;
    try {
      await store.moveTo(picked.directory, onProgress: (d, t) => progress.value = (d, t));
    } catch (e) {
      error = '$e';
    }
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
    _snack(error == null ? tr('Unduhan dipindahkan') : trp('Gagal memindahkan: {e}', {'e': error}));
    await _measure();
  }

  Future<void> _clearImages() async {
    await AppImageCache.instance.emptyCache();
    PaintingBinding.instance.imageCache.clear();
    _snack(tr('Cache gambar dihapus'));
    await _measure();
  }

  Future<void> _clearApi() async {
    await ref.read(jsonCacheProvider).clear();
    _snack(tr('Cache data dihapus'));
    await _measure();
  }

  Future<void> _clearPlugins() async {
    final orphans = ref.read(novelManifestProvider).valueOrNull?.orphans.length ?? 0;
    if (orphans > 0) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(tr('Hapus kode plugin?')),
          content: Text(
            trp('{n} plugin sudah hilang dari repo dan tidak bisa diunduh lagi. ', {'n': orphans}) +
                tr('Buat cadangan (dengan plugin) dulu bila masih ingin memakainya.'),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Batal'))),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(tr('Hapus'))),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    final dir = await _pluginsDir();
    if (await dir.exists()) await dir.delete(recursive: true);
    ref.invalidate(novelManifestProvider);
    _snack(tr('Kode plugin novel dihapus; diunduh lagi saat dibuka'));
    await _measure();
  }

  /// Atur proxy HTTP ("host:port"); "Matikan" = koneksi langsung.
  Future<void> _proxyDialog() async {
    final result = await showDialog<ProxyConfig?>(
      context: context,
      builder: (_) => _ProxyDialog(current: ref.read(proxyConfigProvider)),
    );
    if (result == null) return;
    await ref.read(proxyConfigProvider.notifier).set(result.host.isEmpty ? null : result);
  }

  Future<void> _toggleLock(bool on) async {
    // Pastikan perangkat punya kunci layar & pemiliknya yang menyalakan.
    final ok = await AppLockGate.authenticate(on ? tr('Nyalakan kunci aplikasi') : tr('Matikan kunci aplikasi'));
    if (!mounted) return;
    if (!ok) {
      _snack(on ? tr('Tidak bisa memverifikasi. Pastikan HP punya PIN/pola/sidik jari.') : tr('Verifikasi gagal'));
      return;
    }
    await ref.read(appSettingsProvider.notifier).update((s) => s.copyWith(appLock: on));
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appSettingsProvider);
    final n = ref.read(appSettingsProvider.notifier);
    final theme = Theme.of(context);
    final sizes = _sizes;
    // Bagian bisa dilipat agar daftar tidak terlalu panjang; hanya "Tampilan" terbuka awalnya.
    final query = _searchController.text.trim().toLowerCase();
    var anyShown = false;
    // Teks judul + keterangan sebuah tile (null bila bukan ListTile/SwitchListTile).
    String? textOf(Widget w) {
      final (Widget? t, Widget? sub) = switch (w) {
        ListTile() => (w.title, w.subtitle),
        SwitchListTile() => (w.title, w.subtitle),
        _ => (null, null),
      };
      if (t == null && sub == null) return null;
      String d(Widget? x) => x is Text ? (x.data ?? x.textSpan?.toPlainText() ?? '') : '';
      return '${d(t)} ${d(sub)}'.toLowerCase();
    }

    // Saat mencari: bagian yang judulnya cocok tampil utuh, selain itu hanya
    // tile yang cocok; bagian tanpa kecocokan disembunyikan.
    List<Widget> section(String title, IconData icon, List<Widget> children) {
      var shown = children;
      var open = _open.contains(title);
      if (query.isNotEmpty) {
        final titleHit = tr(title).toLowerCase().contains(query);
        if (!titleHit) {
          shown = [for (final c in children) if ((textOf(c) ?? '').contains(query)) c];
          if (shown.isEmpty) return const [];
        }
        open = true;
      }
      anyShown = true;
      return [
          ExpansionTile(
            key: ValueKey('settings.$title.${query.isEmpty}'),
            initiallyExpanded: open,
            onExpansionChanged: (v) {
              if (query.isNotEmpty) return;
              v ? _open.add(title) : _open.remove(title);
            },
            leading: Icon(icon, color: theme.colorScheme.primary),
            title: Text(tr(title), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            shape: const Border(),
            collapsedShape: const Border(),
            tilePadding: const EdgeInsets.symmetric(horizontal: 16),
            childrenPadding: EdgeInsets.zero,
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            expandedAlignment: Alignment.centerLeft,
            children: shown,
          ),
          const Divider(height: 1),
        ];
    }
    String sizeOf(int? v) => v == null ? 'menghitung…' : _size(v);

    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                controller: _searchController,
                autofocus: true,
                decoration: InputDecoration(hintText: tr('Cari pengaturan…'), border: InputBorder.none),
                onChanged: (_) => setState(() {}),
              )
            : Text(tr('Pengaturan')),
        actions: [
          IconButton(
            tooltip: _searching ? tr('Tutup pencarian') : tr('Cari'),
            icon: Icon(_searching ? Icons.close : Icons.search),
            onPressed: () => setState(() {
              _searching = !_searching;
              if (!_searching) _searchController.clear();
            }),
          ),
        ],
      ),
      body: ListView(
        children: [
          ...section('Tampilan', Icons.palette_outlined, [
          ListTile(
            title: Text(tr('Bahasa')),
            subtitle: Text(tr('Bahasa antarmuka aplikasi')),
            trailing: DropdownButton<AppLanguage>(
              value: s.language,
              onChanged: (v) {
                if (v != null) n.update((x) => x.copyWith(language: v));
              },
              items: [for (final l in AppLanguage.values) DropdownMenuItem(value: l, child: Text(l.label))],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<ThemeMode>(
              segments: [
                ButtonSegment(value: ThemeMode.system, label: Text(tr('Sistem')), icon: const Icon(Icons.brightness_auto)),
                ButtonSegment(value: ThemeMode.light, label: Text(tr('Terang')), icon: const Icon(Icons.light_mode)),
                ButtonSegment(value: ThemeMode.dark, label: Text(tr('Gelap')), icon: const Icon(Icons.dark_mode)),
              ],
              selected: {s.themeMode},
              onSelectionChanged: (v) => n.update((x) => x.copyWith(themeMode: v.first)),
            ),
          ),
          SwitchListTile(
            title: Text(tr('Hitam pekat di tema gelap')),
            subtitle: Text(tr('Hemat baterai di layar OLED')),
            value: s.pureBlack,
            onChanged: (v) => n.update((x) => x.copyWith(pureBlack: v)),
          ),
          SwitchListTile(
            title: Text(tr('Mode e-ink')),
            subtitle: Text(tr('Hitam-putih, tanpa animasi dan efek riak. Cocok untuk layar e-paper.')),
            value: s.eink,
            onChanged: (v) => n.update((x) => x.copyWith(eink: v)),
          ),
          SwitchListTile(
            title: Text(tr('Warna dari wallpaper')),
            subtitle: Text(tr('Material You, perlu Android 12 ke atas')),
            value: s.dynamicColor,
            onChanged: (v) => n.update((x) => x.copyWith(dynamicColor: v)),
          ),
          if (!s.dynamicColor)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final a in AppAccent.values)
                  Tooltip(
                    message: a.label,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () => n.update((x) => x.copyWith(accent: a)),
                      child: Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: a.color,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: theme.colorScheme.outline, width: s.accent == a ? 4 : 2.5),
                        ),
                        child: s.accent == a ? Icon(Icons.check, color: ThemeData.estimateBrightnessForColor(a.color) == Brightness.dark ? Colors.white : Colors.black, size: 22) : null,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          ListTile(
            leading: Icon(_layoutIcon(ref.watch(comicBrowseLayoutProvider))),
            title: Text(tr('Tampilan jelajah komik')),
            subtitle: Text(_layoutSummary(ref.watch(comicBrowseLayoutProvider))),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => showBrowseLayoutSheet(
              context,
              provider: comicBrowseLayoutProvider,
              title: tr('Tampilan jelajah komik'),
            ),
          ),
          ListTile(
            leading: Icon(_layoutIcon(ref.watch(novelBrowseLayoutProvider))),
            title: Text(tr('Tampilan jelajah novel')),
            subtitle: Text(_layoutSummary(ref.watch(novelBrowseLayoutProvider))),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => showBrowseLayoutSheet(
              context,
              provider: novelBrowseLayoutProvider,
              title: tr('Tampilan jelajah novel'),
            ),
          ),
          ]),
          ...section('Privasi & keamanan', Icons.lock_outline, [
          SwitchListTile(
            secondary: const Icon(Icons.fingerprint),
            title: Text(tr('Kunci aplikasi')),
            subtitle: Text(tr('Sidik jari / PIN perangkat saat membuka aplikasi')),
            value: s.appLock,
            onChanged: _toggleLock,
          ),
          if (s.appLock)
            ListTile(
              leading: const SizedBox(width: 24),
              title: Text(tr('Kunci lagi setelah di latar')),
              trailing: DropdownButton<int>(
                value: s.lockAfter.inSeconds,
                items: [
                  DropdownMenuItem(value: 0, child: Text(tr('Langsung'))),
                  DropdownMenuItem(value: 60, child: Text(tr('1 menit'))),
                  DropdownMenuItem(value: 300, child: Text(tr('5 menit'))),
                  DropdownMenuItem(value: 1800, child: Text(tr('30 menit'))),
                ],
                onChanged: (v) => n.update((x) => x.copyWith(lockAfter: Duration(seconds: v ?? 60))),
              ),
            ),
          SwitchListTile(
            secondary: const Icon(Icons.screenshot_monitor_outlined),
            title: Text(tr('Blokir screenshot')),
            subtitle: Text(tr('Cegah screenshot, rekam layar, dan pratinjau aplikasi terbaru')),
            value: s.secureScreen,
            onChanged: (v) => n.update((x) => x.copyWith(secureScreen: v)),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.translate),
            title: Text(tr('Kamus & terjemah online')),
            subtitle: Text(tr('Teks pilihan dikirim ke MyMemory dan dictionaryapi.dev')),
            value: s.lookupConsent,
            onChanged: (v) => n.update((x) => x.copyWith(lookupConsent: v)),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.visibility_off_outlined),
            title: Text(tr('Mode samaran')),
            subtitle: Text(tr('Riwayat & posisi baca tidak dicatat')),
            value: s.incognito,
            onChanged: (v) => n.update((x) => x.copyWith(incognito: v)),
          ),
          ]),
          ...section('Unduhan', Icons.download_outlined, [
          SwitchListTile(
            secondary: const Icon(Icons.auto_delete_outlined),
            title: Text(tr('Hapus unduhan yang sudah dibaca')),
            subtitle: Text(tr('Hapus otomatis bab yang selesai dibaca')),
            value: s.autoDeleteRead,
            onChanged: (v) async {
              await n.update((x) => x.copyWith(autoDeleteRead: v));
              if (v) await ref.read(downloadIndexProvider.notifier).purgeRead();
            },
          ),
          SwitchListTile(
            secondary: const Icon(Icons.download_for_offline_outlined),
            title: Text(tr('Unduh otomatis bab baru')),
            subtitle: Text(tr('Unduh bab baru favorit saat cek pembaruan (maks. 20)')),
            value: s.autoDownloadNew,
            onChanged: (v) => n.update((x) => x.copyWith(autoDownloadNew: v)),
          ),
          ListTile(
            leading: const Icon(Icons.download_for_offline),
            title: Text(tr('Unduh bab berikutnya saat membaca')),
            subtitle: Text(tr('Khusus komik di favorit')),
            trailing: DropdownButton<int>(
              value: downloadAheadChoices.contains(s.downloadAhead) ? s.downloadAhead : 0,
              underline: const SizedBox.shrink(),
              onChanged: (v) => n.update((x) => x.copyWith(downloadAhead: v ?? 0)),
              items: [
                for (final c in downloadAheadChoices)
                  DropdownMenuItem(value: c, child: Text(c == 0 ? tr('Nonaktif') : '$c')),
              ],
            ),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.wifi),
            title: Text(tr('Unduh hanya lewat Wi-Fi')),
            subtitle: Text(tr('Antrean menunggu sampai tersambung Wi-Fi')),
            value: s.downloadWifiOnly,
            onChanged: (v) => n.update((x) => x.copyWith(downloadWifiOnly: v)),
          ),
          ListTile(
            leading: const Icon(Icons.speed_outlined),
            title: Text(tr('Gambar diunduh bersamaan')),
            subtitle: Text(tr('Lebih banyak = lebih cepat, tapi situs bisa memblokir')),
            trailing: DropdownButton<int>(
              value: s.downloadParallel,
              underline: const SizedBox.shrink(),
              items: [for (var i = 1; i <= 4; i++) DropdownMenuItem(value: i, child: Text('$i'))],
              onChanged: (v) => n.update((x) => x.copyWith(downloadParallel: v ?? 2)),
            ),
          ),
          ]),
          ...section('Jaringan', Icons.language_outlined, [
          ListTile(
            leading: const Icon(Icons.shield_outlined),
            title: Text(tr('DNS over HTTPS (DoH)')),
            subtitle: Text(tr('Nyalakan bila situs diblokir provider internet')),
            trailing: DropdownButton<DohProvider>(
              value: ref.watch(dohProviderProvider),
              items: [for (final d in DohProvider.values) DropdownMenuItem(value: d, child: Text(d.label))],
              onChanged: (v) => ref.read(dohProviderProvider.notifier).set(v ?? DohProvider.none),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.vpn_lock_outlined),
            title: Text(tr('Proxy HTTP')),
            subtitle: Text(ref.watch(proxyConfigProvider)?.toString() ?? tr('Mati (koneksi langsung)')),
            onTap: _proxyDialog,
          ),
          ]),
          ...section('Sumber', Icons.extension_outlined, [
          SwitchListTile(
            secondary: const Icon(Icons.eighteen_up_rating_outlined),
            title: Text(tr('Tampilkan sumber NSFW (18+)')),
            subtitle: Text(tr('Sumber komik khusus dewasa ikut tampil di daftar')),
            value: ref.watch(showNsfwSourcesProvider),
            onChanged: (v) => ref.read(showNsfwSourcesProvider.notifier).set(v),
          ),
          Builder(builder: (context) {
            final orphans = ref.watch(sourceCatalogStateProvider.select((s) => s.catalog.orphans.length));
            return ListTile(
              leading: const Icon(Icons.collections_bookmark_outlined),
              title: Text(tr('Repo sumber komik')),
              subtitle: Text(
                trp('{n} repo + katalog bawaan', {'n': ref.watch(sourceCatalogReposProvider).length}) +
                (orphans > 0 ? ' · ${trp('{n} sumber tanpa repo', {'n': orphans})}' : ''),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/source-repos'),
            );
          }),
          ListTile(
            leading: const Icon(Icons.hub_outlined),
            title: Text(tr('Repo plugin novel')),
            subtitle: Text(
              trp('{n} repo', {'n': ref.watch(novelReposProvider).length}) +
              ((ref.watch(novelManifestProvider).valueOrNull?.orphans.length ?? 0) > 0 ? ' · ${trp('{n} plugin tanpa repo', {'n': ref.watch(novelManifestProvider).valueOrNull!.orphans.length})}' : ''),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/novel-repos'),
          ),
          ]),
          ...section('Tracker', Icons.sync_alt, [
          for (final t in ref.watch(trackersProvider)) TrackerSettingsTile(tracker: t),
          ]),
          ...section('Penyimpanan', Icons.storage_outlined, [
          ListTile(
            leading: const Icon(Icons.image_outlined),
            title: Text(tr('Cache gambar')),
            subtitle: Text('${sizeOf(sizes?.images)} · ${tr('sampul & halaman komik yang pernah dibuka')}'),
            trailing: TextButton(onPressed: _clearImages, child: Text(tr('Hapus'))),
          ),
          ListTile(
            leading: const Icon(Icons.speed_outlined),
            title: Text(tr('Batas cache gambar')),
            subtitle: Text(tr('Entri yang paling lama tidak dibuka dibuang bila lewat batas')),
            trailing: DropdownButton<int>(
              value: const [0, 100, 250, 500, 1000, 2000].contains(s.imageCacheMb) ? s.imageCacheMb : 500,
              onChanged: (v) async {
                if (v == null) return;
                await n.update((x) => x.copyWith(imageCacheMb: v));
                await AppImageCache.instance.trimTo(v * 1024 * 1024);
                _measure();
              },
              items: [
                for (final mb in const [0, 100, 250, 500, 1000, 2000])
                  DropdownMenuItem(value: mb, child: Text(mb == 0 ? tr('Tanpa batas') : '$mb MB')),
              ],
            ),
          ),
          ListTile(
            leading: const Icon(Icons.storage_outlined),
            title: Text(tr('Cache data')),
            subtitle: Text('${sizeOf(sizes?.api)} · ${tr('detail & daftar bab novel untuk offline')}'),
            trailing: TextButton(onPressed: _clearApi, child: Text(tr('Hapus'))),
          ),
          ListTile(
            leading: const Icon(Icons.extension_outlined),
            title: Text(tr('Kode plugin novel')),
            subtitle: Text('${sizeOf(sizes?.plugins)} · ${tr('diunduh lagi saat plugin dibuka')}'),
            trailing: TextButton(onPressed: _clearPlugins, child: Text(tr('Hapus'))),
          ),
          ListTile(
            leading: const Icon(Icons.download_outlined),
            title: Text(tr('Unduhan')),
            subtitle: Text(sizeOf(sizes?.downloads)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              await context.push('/downloads');
              _measure();
            },
          ),
          ListTile(
            leading: const Icon(Icons.folder_outlined),
            title: Text(tr('Lokasi unduhan')),
            subtitle: Text(ref.watch(downloadStoreProvider).root.path, style: const TextStyle(fontSize: 12)),
            onTap: _pickDownloadLocation,
          ),
          ]),
          ...section('Data', Icons.folder_open_outlined, [
          ListTile(
            leading: const Icon(Icons.insights_outlined),
            title: Text(tr('Statistik baca')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/stats'),
          ),
          ListTile(
            leading: const Icon(Icons.dns_outlined),
            title: Text(tr('Server OPDS')),
            subtitle: Text(tr('Unduh dari Komga, Kavita, Calibre-Web')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/opds'),
          ),
          ListTile(
            leading: const Icon(Icons.backup_outlined),
            title: Text(tr('Cadangkan & pulihkan')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/backup'),
          ),
          ListTile(
            leading: const Icon(Icons.bug_report_outlined),
            title: Text(tr('Log error')),
            subtitle: Text(tr('Catatan error lokal, tidak dikirim otomatis')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/crash-log'),
          ),
          ]),
          ...section('Tentang', Icons.info_outline, [
          ListTile(
            leading: const Icon(Icons.system_update_outlined),
            title: Text(tr('Periksa pembaruan')),
            subtitle: Text(switch (ref.watch(appVersionProvider)) {
              AsyncData(:final value) when value != null => trp('Versi {value} · dari GitHub Releases', {'value': value}),
              _ => tr('Dari GitHub Releases'),
            }),
            onTap: () => checkForUpdatesNow(context, ref),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.update),
            title: Text(tr('Cek pembaruan otomatis')),
            subtitle: Text(tr('Saat aplikasi dibuka, paling sering sekali sehari')),
            value: ref.watch(checkUpdatesProvider),
            onChanged: (v) => ref.read(checkUpdatesProvider.notifier).set(v),
          ),
          ]),
          if (query.isNotEmpty && !anyShown)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Center(child: Text(tr('Tidak ada pengaturan yang cocok'))),
            ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

/// Dialog proxy. Controller dibuang di [State.dispose] (setelah animasi tutup
/// selesai), bukan segera setelah dialog ditutup.
class _ProxyDialog extends StatefulWidget {
  const _ProxyDialog({required this.current});

  final ProxyConfig? current;

  @override
  State<_ProxyDialog> createState() => _ProxyDialogState();
}

class _ProxyDialogState extends State<_ProxyDialog> {
  late final _controller = TextEditingController(text: widget.current?.toString() ?? '');
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final parsed = ProxyConfig.tryParse(_controller.text);
    if (parsed == null) {
      setState(() => _error = tr('Tulis seperti 192.168.1.5:8080'));
    } else {
      Navigator.pop(context, parsed);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr('Proxy HTTP')),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        TextField(
          controller: _controller,
          autofocus: true,
          keyboardType: TextInputType.url,
          onSubmitted: (_) => _save(),
          decoration: InputDecoration(
            labelText: tr('Alamat proxy (host:port)'),
            hintText: '192.168.1.5:8080',
            errorText: _error,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          tr('Berlaku untuk sumber, gambar, plugin novel, dan tracker. Tidak mendukung SOCKS maupun login proxy. Jaringan lokal (LAN) tetap langsung; WebView tidak lewat proxy.'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Batal'))),
        if (widget.current != null)
          TextButton(
            onPressed: () => Navigator.pop(context, const ProxyConfig(host: '', port: 0)),
            child: Text(tr('Matikan')),
          ),
        FilledButton(onPressed: _save, child: Text(tr('Simpan'))),
      ],
    );
  }
}
