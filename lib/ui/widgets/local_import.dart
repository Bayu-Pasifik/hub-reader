import 'package:file_picker/file_picker.dart';
import '../../core/i18n/strings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../novels/local_epub.dart';
import '../../sources/local/local_source.dart';
import '../router.dart';

/// Nama seri awal dari nama file: buang ekstensi dan penanda bab
/// ("Solo Leveling - Chapter 12.cbz" → "Solo Leveling").
String guessSeriesName(List<String> fileNames) {
  if (fileNames.isEmpty) return '';
  String clean(String name) {
    final dot = name.lastIndexOf('.');
    var s = dot > 0 ? name.substring(0, dot) : name;
    s = s.replaceAll('_', ' ');
    s = s.replaceFirst(
        RegExp(r'[\s\-–—:#,]*(?:vol(?:ume)?|ch(?:apter)?|bab|ep(?:isode)?|c|v)?\.?\s*\d+(?:[.,]\d+)?.*$', caseSensitive: false),
        '');
    return s.trim();
  }

  final names = fileNames.map(clean).where((s) => s.isNotEmpty).toList();
  if (names.isEmpty) return '';
  // Awalan bersama dari semua nama (per kata).
  var prefix = names.first.split(' ');
  for (final n in names.skip(1)) {
    final words = n.split(' ');
    var i = 0;
    while (i < prefix.length && i < words.length && prefix[i].toLowerCase() == words[i].toLowerCase()) {
      i++;
    }
    prefix = prefix.sublist(0, i);
  }
  final common = prefix.join(' ').trim();
  return common.isNotEmpty ? common : names.first;
}

/// Pilih CBZ/ZIP (komik) dan/atau EPUB (novel). EPUB langsung disalin ke
/// sumber novel Lokal; arsip komik ditanya nama serinya lalu disalin ke
/// folder seri. Setelah selesai, seri/novel yang diimpor dibuka.
Future<void> importLocalFiles(BuildContext context, {bool epubOnly = false}) async {
  final List<PlatformFile> picked;
  try {
    picked = await FilePicker.pickFiles(
      dialogTitle: epubOnly ? tr('Pilih novel (EPUB)') : tr('Pilih komik (CBZ/ZIP) atau novel (EPUB)'),
      type: FileType.custom,
      allowedExtensions: epubOnly ? const ['epub'] : const ['cbz', 'zip', 'epub'],
    );
  } catch (e) {
    if (context.mounted) _snack(context, trp('Gagal membuka pemilih file: {e}', {'e': e}));
    return;
  }
  final epubs = picked.where((f) => f.name.toLowerCase().endsWith('.epub')).toList();
  final files = epubOnly ? <PlatformFile>[] : picked.where((f) => LocalSource.isArchive(f.name)).toList();
  if (!context.mounted) return;
  if (files.isEmpty && epubs.isEmpty) {
    if (picked.isNotEmpty) {
      _snack(context, epubOnly ? tr('Hanya file .epub yang bisa diimpor.') : tr('Hanya file .cbz, .zip, atau .epub yang bisa diimpor.'));
    }
    return;
  }
  if (epubs.isNotEmpty) {
    final paths = <String>[];
    Object? error;
    await _withProgress(context, () async {
      for (final f in epubs) {
        try {
          paths.add(await LocalNovelSource.importFile(f.name, f.xFile.saveTo));
        } catch (e) {
          error = e;
        }
      }
    });
    if (!context.mounted) return;
    _snack(context, error == null ? trp('{length} EPUB diimpor', {'length': paths.length}) : trp('{length} EPUB diimpor, sebagian gagal: {error}', {'length': paths.length, 'error': error}));
    if (files.isEmpty) {
      if (paths.length == 1) {
        context.push(novelDetailLocation(LocalNovelSource.pluginId, paths.single));
      } else if (paths.isNotEmpty) {
        context.push(novelBrowseLocation(LocalNovelSource.pluginId));
      }
      return;
    }
  }

  final controller = TextEditingController(text: guessSeriesName([for (final f in files) f.name]));
  final series = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(trp('Impor {n} file', {'n': files.length})),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('Satu file = satu bab. File disalin ke folder seri di bawah ini.')),
          const SizedBox(height: 12),
          TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(labelText: tr('Judul seri'), border: const OutlineInputBorder()),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Batal'))),
        FilledButton(
          onPressed: () => Navigator.pop(context, controller.text.trim()),
          child: Text(tr('Impor')),
        ),
      ],
    ),
  );
  if (series == null || series.isEmpty || !context.mounted) return;

  String? url;
  Object? error;
  await _withProgress(context, () async {
    try {
      url = await LocalSource.importFiles(series, [
        for (final f in files) (name: f.name, saveTo: f.xFile.saveTo),
      ]);
    } catch (e) {
      error = e;
    }
  });
  if (!context.mounted) return;
  if (url == null) {
    _snack(context, trp('Impor gagal: {error}', {'error': error}));
    return;
  }
  _snack(context, trp('{length} file diimpor ke "{series}"', {'length': files.length, 'series': series}));
  context.push(sourceMangaLocation(LocalSource.sourceId, url!));
}

Future<void> _withProgress(BuildContext context, Future<void> Function() work) async {
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    useRootNavigator: true,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(children: [const CircularProgressIndicator(), const SizedBox(width: 20), Text(tr('Menyalin…'))]),
      ),
    ),
  );
  try {
    await work();
  } finally {
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
  }
}

void _snack(BuildContext context, String text) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text)));
