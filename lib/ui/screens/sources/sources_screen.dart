import '../../widgets/menu_items.dart';
import '../../theme/neo_brutal.dart';
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/net/cleartext.dart';
import '../../../sources/models.dart';
import '../../../sources/local/local_source.dart';
import '../../../sources/source.dart';
import '../../haptics.dart';
import '../../../state/download_providers.dart';
import '../../../state/pinned_sources_provider.dart';
import '../../../state/source_health_provider.dart';
import '../../../state/source_settings_provider.dart';
import '../../../state/source_providers.dart';
import '../../router.dart';
import '../../widgets/layout.dart';
import '../../widgets/local_import.dart';
import '../../widgets/source_widgets.dart';
import '../../../core/i18n/strings.dart';

/// Nama bahasa untuk judul kelompok (kode dari katalog keiyoushi).
const _languageNames = {
  'local': 'Lokal',
  'id': 'Indonesia',
  'en': 'English',
  'all': 'Multi-bahasa',
  'ar': 'العربية (Arab)',
  'cs': 'Čeština',
  'de': 'Deutsch',
  'es': 'Español',
  'es-419': 'Español (Latinoamérica)',
  'fr': 'Français',
  'it': 'Italiano',
  'ja': '日本語 (Jepang)',
  'ko': '한국어 (Korea)',
  'pt': 'Português',
  'pt-BR': 'Português (Brasil)',
  'ru': 'Русский (Rusia)',
  'th': 'ไทย (Thai)',
  'tr': 'Türkçe',
  'uk': 'Українська',
  'vi': 'Tiếng Việt',
  'zh': '中文 (Tionghoa)',
};

/// Penanda kelompok "Disematkan" pada baris daftar (bukan kode bahasa).
const _pinnedGroup = '_pinned';
const _recentGroup = '_recent';

/// Sumber rusak/mati ke bawah; sisanya (termasuk yang belum dicek) tetap di tempatnya supaya urutan stabil.
int _problemRank(SourceHealth? h) => switch (h?.status) {
      HealthStatus.dead || HealthStatus.broken => 1,
      _ => 0,
    };

String languageName(String code) => tr(_languageNames[code] ?? code.toUpperCase());

/// Urutan bahasa: Indonesia, English, lalu sisanya menurut jumlah sumber.
List<String> _orderedLanguages(Map<String, int> counts) => counts.keys.toList()
  ..sort((a, b) {
    int rank(String l) => switch (l) { 'local' => -1, 'id' => 0, 'en' => 1, _ => 2 };
    final r = rank(a).compareTo(rank(b));
    return r != 0 ? r : counts[b]!.compareTo(counts[a]!);
  });

/// Tab "Sumber": extension on-device dikelompokkan per bahasa, dengan
/// pencarian, filter bahasa, dan toggle sumber 18+.
class SourcesScreen extends ConsumerStatefulWidget {
  const SourcesScreen({super.key});

  @override
  ConsumerState<SourcesScreen> createState() => _SourcesScreenState();
}

class _SourcesScreenState extends ConsumerState<SourcesScreen> {
  final _search = TextEditingController();
  bool _searching = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final registry = ref.watch(sourceRegistryProvider);
    final showNsfw = ref.watch(showNsfwSourcesProvider);
    final selectedLang = ref.watch(sourceLanguageProvider);
    final queueCount = ref.watch(downloadQueueProvider.select((q) => q.length));
    final health = ref.watch(sourceHealthProvider);
    final hideDead = ref.watch(hideDeadSourcesProvider);
    final run = ref.watch(healthRunProvider);
    final pinned = ref.watch(pinnedComicSourcesProvider);
    final recent = ref.watch(recentComicSourcesProvider);
    final scheme = Theme.of(context).colorScheme;

    final visible = registry.sources
        .where((s) => showNsfw || s.contentWarning != ContentWarning.nsfw)
        .where((s) => !hideDead || health[s.id]?.status != HealthStatus.dead)
        .toList();
    final counts = <String, int>{};
    for (final s in visible) {
      counts[s.lang] = (counts[s.lang] ?? 0) + 1;
    }
    final languages = _orderedLanguages(counts);
    final lang = languages.contains(selectedLang) ? selectedLang : null;

    final query = _search.text.trim().toLowerCase();
    final filtered = visible.where((s) {
      if (lang != null && s.lang != lang) return false;
      if (query.isEmpty) return true;
      return s.name.toLowerCase().contains(query) || s.baseUrl.toLowerCase().contains(query);
    }).toList();

    // Baris datar: sumber yang disematkan, lalu header bahasa dan sumbernya (urut nama).
    // Yang disematkan tampil apa pun filter bahasanya (pencarian tetap berlaku).
    final rows = <Object>[];
    final pinnedRows = visible
        .where((s) => pinned.contains(s.id))
        .where((s) => query.isEmpty || s.name.toLowerCase().contains(query) || s.baseUrl.toLowerCase().contains(query))
        .toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    if (pinnedRows.isNotEmpty) {
      rows.add((lang: _pinnedGroup, count: pinnedRows.length));
      rows.addAll(pinnedRows);
    }
    // Terakhir dipakai: tampil di bawah yang disematkan, urut paling baru. Disembunyikan saat mencari.
    final recentRows = query.isEmpty
        ? [
            for (final id in recent)
              for (final s in visible)
                if (s.id == id && !pinned.contains(id) && s is! LocalSource) s,
          ]
        : const <MangaSource>[];
    if (recentRows.isNotEmpty) {
      rows.add((lang: _recentGroup, count: recentRows.length));
      rows.addAll(recentRows);
    }
    final recentIds = {for (final s in recentRows) s.id};
    for (final l in languages) {
      // Urut nama (stabil: membuka sumber tidak memindahkannya); hanya yang rusak/mati ke bawah.
      final group = filtered.where((s) => s.lang == l && !pinned.contains(s.id) && !recentIds.contains(s.id)).toList()
        ..sort((a, b) {
          final r = _problemRank(health[a.id]).compareTo(_problemRank(health[b.id]));
          return r != 0 ? r : a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
      if (group.isEmpty) continue;
      rows.add((lang: l, count: group.length));
      rows.addAll(group);
    }

    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                controller: _search,
                autofocus: true,
                decoration: InputDecoration(hintText: tr('Cari sumber…'), border: InputBorder.none),
                onChanged: (_) => setState(() {}),
              )
            : Text(tr('Komik')),
        actions: [
          IconButton(
            tooltip: _searching ? tr('Tutup pencarian') : tr('Cari sumber'),
            icon: Icon(_searching ? Icons.close : Icons.search),
            onPressed: () => setState(() {
              _searching = !_searching;
              if (!_searching) _search.clear();
            }),
          ),
          IconButton(
            tooltip: tr('Cari komik di semua sumber'),
            icon: const Icon(Icons.travel_explore),
            onPressed: () => context.push(comicGlobalSearchLocation()),
          ),
          IconButton(
            tooltip: tr('Unduhan'),
            icon: Badge(
              isLabelVisible: queueCount > 0,
              label: Text('$queueCount'),
              child: const Icon(Icons.download_outlined),
            ),
            onPressed: () => context.push('/downloads'),
          ),
          PopupMenuButton<String>(
            onSelected: (v) {
              final healthNotifier = ref.read(sourceHealthProvider.notifier);
              switch (v) {
                case 'check':
                  // Cek sumber yang sedang tampil (ikut filter bahasa & pencarian).
                  healthNotifier.checkAll([for (final s in filtered) if (s is! LocalSource) s]);
                case 'stop':
                  healthNotifier.stop();
                case 'dead':
                  ref.read(hideDeadSourcesProvider.notifier).set(!hideDead);
                case 'import':
                  importLocalFiles(context);
              }
            },
            itemBuilder: (_) => [
              run.running
                  ? PopupMenuItem(value: 'stop', child: Text(tr('Hentikan pengecekan')))
                  : PopupMenuItem(value: 'check', child: Text(trp('Cek {n} sumber', {'n': filtered.where((s) => s is! LocalSource).length}))),
              PopupMenuItem(value: 'import', child: Text(tr('Impor file (CBZ/ZIP/EPUB)'))),
              ToggleMenuItem<String>(value: 'dead', checked: hideDead, child: Text(tr('Sembunyikan sumber mati'))),
            ],
          ),
        ],
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(chipRowHeight(context) + 4),
          child: Column(
            children: [
              SizedBox(
                height: chipRowHeight(context),
                child: ScrollEndFade(
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(trp('Semua ({n})', {'n': visible.length})),
                        selected: lang == null,
                        onSelected: (_) => ref.read(sourceLanguageProvider.notifier).set(null),
                      ),
                    ),
                    for (final l in languages)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text('${l == 'local' ? tr('Lokal') : l.toUpperCase()} (${counts[l]})'),
                          selected: lang == l,
                          onSelected: (_) => ref.read(sourceLanguageProvider.notifier).set(l),
                        ),
                      ),
                  ],
                ),
                ),
              ),
              SizedBox(
                height: 4,
                child:
                    run.running ? LinearProgressIndicator(value: run.total == 0 ? null : run.done / run.total) : null,
              ),
            ],
          ),
        ),
      ),
      body: rows.isEmpty
          ? Center(child: Text(tr('Tidak ada sumber yang cocok.')))
          : ListView.builder(
              itemCount: rows.length,
              itemBuilder: (context, i) {
                final row = rows[i];
                if (row is ({String lang, int count})) {
                  return Container(
                    color: scheme.surfaceContainerHigh,
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                    child: Text(
                      '${row.lang == _pinnedGroup ? tr('Disematkan') : row.lang == _recentGroup ? tr('Terakhir dipakai') : languageName(row.lang)} · ${row.count}',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  );
                }
                final source = row as MangaSource;
                return _SourceTile(
                  source: source,
                  experimental: registry.experimentalIds.contains(source.id),
                  health: health[source.id],
                  pinned: pinned.contains(source.id),
                );
              },
            ),
    );
  }
}

class _SourceTile extends ConsumerWidget {
  const _SourceTile({required this.source, required this.experimental, required this.health, required this.pinned});

  final MangaSource source;
  final bool experimental;
  final SourceHealth? health;
  final bool pinned;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = source;
    final host = Uri.tryParse(s.baseUrl)?.host ?? s.baseUrl;
    final overridden = s is HttpSource && s.baseUrl != s.defaultBaseUrl;
    final scheme = Theme.of(context).colorScheme;
    final status = health?.status;
    final (Color? color, IconData? icon) = switch (status) {
      HealthStatus.ok => (Colors.green.shade600, Icons.check_circle),
      HealthStatus.cloudflare => (Colors.orange.shade700, Icons.shield),
      HealthStatus.broken => (Colors.amber.shade800, Icons.warning_rounded),
      HealthStatus.dead => (scheme.error, Icons.cancel),
      null => (null, null),
    };
    final detail = health?.detail;
    // Domain di baris sendiri (boleh dua baris) supaya tidak terpotong; status hanya bila bermasalah.
    final hostLine = s is LocalSource ? tr('File di perangkat') : host + (overridden ? tr(' (diubah)') : '') + (experimental ? ' · eksperimental' : '');
    final statusLine = status != null && status != HealthStatus.ok
        ? status.label + (detail != null ? ' (${tr(detail)})' : '')
        : null;

    final tile = ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      leading: Badge(
        isLabelVisible: icon != null,
        backgroundColor: Colors.transparent,
        offset: const Offset(4, 26),
        label: icon == null ? null : Icon(icon, size: 16, color: color),
        child: NeoAvatar(child: Text(s.name.characters.first.toUpperCase())),
      ),
      title: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            hostLine,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: experimental ? scheme.tertiary : null),
          ),
          // "Aman" ada di hampir semua sumber, jadi tidak ditampilkan; hanya yang perlu perhatian.
          // Di bawah domain (bukan di kanan) supaya tidak menyempitkan domain di font besar.
          if (s.contentWarning != ContentWarning.safe)
            Padding(padding: const EdgeInsets.only(top: 4), child: ContentWarningChip(warning: s.contentWarning)),
          if (statusLine != null)
            Text(statusLine, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: color)),
        ],
      ),
      // Tekan lama = menu: cek ulang sumber ini, atau ganti domain.
      onLongPress: () async {
        final action = await showModalBottomSheet<String>(
          context: context,
          showDragHandle: true,
          builder: (sheet) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(title: Text(s.name, style: Theme.of(sheet).textTheme.titleMedium), subtitle: Text(host)),
                ListTile(
                  leading: const Icon(Icons.health_and_safety_outlined),
                  title: Text(tr('Cek ulang sumber ini')),
                  onTap: () => Navigator.pop(sheet, 'check'),
                ),
                if (s is HttpSource)
                  ListTile(
                    leading: const Icon(Icons.edit_outlined),
                    title: Text(tr('Ganti domain')),
                    onTap: () => Navigator.pop(sheet, 'domain'),
                  ),
              ],
            ),
          ),
        );
        if (!context.mounted || action == null) return;
        if (action == 'domain' && s is HttpSource) {
          showDialog<void>(context: context, builder: (_) => _BaseUrlDialog(source: s));
          return;
        }
        final messenger = ScaffoldMessenger.of(context);
        messenger.showSnackBar(SnackBar(content: Text(trp('Mengecek {name}…', {'name': s.name})), duration: const Duration(seconds: 1)));
        final h = await ref.read(sourceHealthProvider.notifier).check(s);
        final d = h.detail;
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text('${s.name}: ${h.status.label}${d != null ? ' (${tr(d)})' : ''}')));
      },
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
                spacing: 6,
        children: [
          IconButton(
            tooltip: pinned ? tr('Lepas sematan') : tr('Sematkan'),
            isSelected: pinned,
            // Tanpa bingkai tebal: di daftar panjang tombol sematan tidak perlu menonjol.
            style: IconButton.styleFrom(shape: const CircleBorder()),
            icon: const Icon(Icons.push_pin_outlined),
            selectedIcon: const Icon(Icons.push_pin),
            onPressed: () {
              Haptics.tap();
              ref.read(pinnedComicSourcesProvider.notifier).toggle(s.id);
            },
          ),
        ],
      ),
      onTap: () => context.push(sourceBrowseLocation(s.id)),
    );
    // Daftar sumber bisa ratusan baris: pakai baris datar dengan garis tipis, bukan kotak tebal,
    // supaya lebih banyak sumber muat dan mudah dipindai.
    final boxed = DecoratedBox(
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: scheme.outlineVariant, width: 1))),
      child: tile,
    );
    // Sumber mati diredupkan, tapi tetap bisa dibuka (mis. setelah ganti domain).
    return status == HealthStatus.dead ? Opacity(opacity: 0.55, child: boxed) : boxed;
  }
}

/// Ganti domain sumber tanpa build ulang (situs sering pindah domain).
class _BaseUrlDialog extends ConsumerStatefulWidget {
  const _BaseUrlDialog({required this.source});

  final HttpSource source;

  @override
  ConsumerState<_BaseUrlDialog> createState() => _BaseUrlDialogState();
}

class _BaseUrlDialogState extends ConsumerState<_BaseUrlDialog> {
  late final _controller = TextEditingController(text: widget.source.baseUrl);
  String? _testResult;
  bool _testing = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String? get _error {
    final uri = Uri.tryParse(_controller.text.trim());
    if (uri == null || !uri.hasScheme || !uri.scheme.startsWith('http') || uri.host.isEmpty) {
      return tr('Masukkan URL lengkap, mis. https://domain-baru.com');
    }
    if (!isCleartextAllowed(uri)) return tr('Situs publik wajib memakai https://');
    return null;
  }

  Future<void> _test() async {
    if (_error != null) return;
    setState(() {
      _testing = true;
      _testResult = null;
    });
    String result;
    try {
      final res = await Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 15),
        responseType: ResponseType.plain,
        validateStatus: (_) => true,
        headers: {'User-Agent': HttpSource.userAgent},
      )).get<String>(_controller.text.trim());
      final cf = (res.data ?? '').contains('Just a moment');
      result = res.statusCode == 200
          ? tr('Terhubung (HTTP 200)')
          : 'HTTP ${res.statusCode}${cf ? ' — ${tr('perlu verifikasi Cloudflare')}' : ''}';
    } on DioException catch (e) {
      result = trp('Gagal terhubung: {name}', {'name': e.type.name});
    }
    if (mounted) {
      setState(() {
        _testing = false;
        _testResult = result;
      });
    }
  }

  Future<void> _save() async {
    if (_error != null) return;
    await ref
        .read(sourceBaseUrlProvider.notifier)
        .set(widget.source.id, _controller.text, currentUrl: widget.source.baseUrl);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _reset() async {
    await ref.read(sourceBaseUrlProvider.notifier).reset(
          widget.source.id,
          currentUrl: widget.source.baseUrl,
          defaultUrl: widget.source.defaultBaseUrl,
        );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(trp('Domain {name}', {'name': widget.source.name})),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _controller,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: InputDecoration(labelText: tr('Base URL'), errorText: _error),
            onChanged: (_) => setState(() => _testResult = null),
          ),
          const SizedBox(height: 8),
          Text(trp('Bawaan: {url}', {'url': widget.source.defaultBaseUrl}), style: theme.textTheme.bodySmall),
          const SizedBox(height: 4),
          Text(
            tr('Favorit & riwayat dari domain lama tetap bisa dibuka (dialihkan otomatis).'),
            style: theme.textTheme.bodySmall,
          ),
          if (_testing) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
          if (_testResult != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_testResult!, style: theme.textTheme.bodyMedium),
            ),
        ],
      ),
      actions: [
        TextButton(onPressed: _testing ? null : _test, child: Text(tr('Tes'))),
        TextButton(onPressed: _reset, child: Text(tr('Bawaan'))),
        FilledButton(onPressed: _error == null ? _save : null, child: Text(tr('Simpan'))),
      ],
    );
  }
}
