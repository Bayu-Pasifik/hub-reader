import '../../widgets/swatch_button.dart';
import 'dart:async';
import '../../../core/i18n/strings.dart';
import 'dart:io' show Directory;

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/platform/reader_bridge.dart';
import '../../../novels/lookup.dart';
import '../../../state/novel_providers.dart';

/// Pembaca novel: teks bab dengan gaya sendiri (ukuran huruf, tema), posisi

/// Lembar pengaturan teks pembaca novel dan lembar kamus/terjemah teks terpilih.
class NovelReaderSettingsSheet extends ConsumerWidget {
  const NovelReaderSettingsSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(novelReaderSettingsProvider);
    final n = ref.read(novelReaderSettingsProvider.notifier);
    const themes = {
      NovelReaderTheme.system: 'Sistem',
      NovelReaderTheme.light: 'Terang',
      NovelReaderTheme.sepia: 'Sepia',
      NovelReaderTheme.dark: 'Gelap',
      NovelReaderTheme.black: 'Hitam',
    };
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final e in themes.entries)
                ChoiceChip(
                  label: Text(tr(e.value)),
                  selected: s.theme == e.key,
                  onSelected: (_) => n.update((x) => x.copyWith(theme: e.key)),
                ),
            ]),
            const SizedBox(height: 8),
            _slider(context, tr('Ukuran huruf'), s.fontSize, 12, 32, 20, (v) => n.update((x) => x.copyWith(fontSize: v)),
                s.fontSize.toStringAsFixed(0)),
            _slider(context, tr('Jarak baris'), s.lineHeight, 1.1, 2.4, 13,
                (v) => n.update((x) => x.copyWith(lineHeight: v)), s.lineHeight.toStringAsFixed(1)),
            _slider(context, tr('Margin'), s.padding, 6, 40, 17, (v) => n.update((x) => x.copyWith(padding: v)),
                s.padding.toStringAsFixed(0)),
            Row(
              children: [
                SizedBox(width: 110, child: Text(tr('Huruf'))),
                Expanded(
                  child: Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final f in NovelFont.values)
                      ChoiceChip(
                        label: Text(f.label, style: TextStyle(fontFamily: f.family)),
                        selected: s.font == f,
                        onSelected: (_) => n.update((x) => x.copyWith(font: f)),
                      ),
                  ]),
                ),
              ],
            ),
            _slider(context, tr('Jarak paragraf'), s.paragraphSpacing, 0, 2, 20,
                (v) => n.update((x) => x.copyWith(paragraphSpacing: v)), s.paragraphSpacing.toStringAsFixed(1)),
            Row(
              children: [
                SizedBox(width: 110, child: Text(tr('Font kustom'))),
                Expanded(
                  child: Wrap(spacing: 6, runSpacing: 6, children: [
                    ActionChip(
                      avatar: const Icon(Icons.upload_file, size: 18),
                      label: Text(s.customFontPath == null ? tr('Impor TTF/OTF') : _fileName(s.customFontPath!)),
                      onPressed: () => _importFont(context, n),
                    ),
                    if (s.customFontPath != null)
                      ActionChip(
                        label: Text(tr('Hapus')),
                        onPressed: () => n.update((x) => x.copyWith(customFontPath: null)),
                      ),
                  ]),
                ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('Teks tebal')),
              value: s.bold,
              onChanged: (v) => n.update((x) => x.copyWith(bold: v)),
            ),
            Row(
              children: [
                SizedBox(width: 110, child: Text(tr('Perataan'))),
                Expanded(
                  child: Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final e in const {
                      NovelAlign.start: 'Kiri',
                      NovelAlign.justify: 'Kiri-kanan',
                      NovelAlign.center: 'Tengah',
                      NovelAlign.end: 'Kanan',
                    }.entries)
                      ChoiceChip(
                        label: Text(tr(e.value)),
                        selected: s.align == e.key,
                        onSelected: (_) => n.update((x) => x.copyWith(align: e.key)),
                      ),
                  ]),
                ),
              ],
            ),
            _colorRow(context, tr('Warna latar'), s.customBg, _bgSwatches, (c) => n.update((x) => x.copyWith(customBg: c))),
            _colorRow(context, tr('Warna teks'), s.customFg, _fgSwatches, (c) => n.update((x) => x.copyWith(customFg: c))),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('Tarik di akhir bab untuk lanjut')),
              value: s.autoNext,
              onChanged: (v) => n.update((x) => x.copyWith(autoNext: v)),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('Tombol volume untuk menggulir')),
              subtitle: Text(tr('Volume turun = halaman berikutnya')),
              value: s.volumeKeys,
              onChanged: (v) => n.update((x) => x.copyWith(volumeKeys: v)),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('Orientasi layar')),
              trailing: DropdownButton<ReaderOrientation>(
                value: s.orientation,
                onChanged: (v) => n.update((x) => x.copyWith(orientation: v)),
                items: [
                  for (final o in ReaderOrientation.values) DropdownMenuItem(value: o, child: Text(o.label)),
                ],
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('Layar tetap menyala')),
              value: s.keepScreenOn,
              onChanged: (v) => n.update((x) => x.copyWith(keepScreenOn: v)),
            ),
            _slider(context, tr('Gulir otomatis'), s.autoScrollSpeed, 10, 200, 19,
                (v) => n.update((x) => x.copyWith(autoScrollSpeed: v)), s.autoScrollSpeed.toStringAsFixed(0)),
            const Divider(),
            Text(tr('Suara (TTS)'), style: Theme.of(context).textTheme.titleSmall),
            _slider(context, 'Kecepatan', s.ttsRate, 0.1, 1.0, 18, (v) => n.update((x) => x.copyWith(ttsRate: v)),
                '${(s.ttsRate * 2).toStringAsFixed(1)}x'),
            _slider(context, tr('Nada'), s.ttsPitch, 0.5, 2.0, 15, (v) => n.update((x) => x.copyWith(ttsPitch: v)),
                s.ttsPitch.toStringAsFixed(1)),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('Lanjut ke bab berikutnya')),
              value: s.ttsAutoNext,
              onChanged: (v) => n.update((x) => x.copyWith(ttsAutoNext: v)),
            ),
          ],
        ),
      ),
    );
  }

  static const _bgSwatches = [
    0xFFFFFFFF, 0xFFF4ECD8, 0xFFE8F0E3, 0xFFDDE7F0, 0xFF2B2B2B, 0xFF1E1F22, 0xFF0B1A2B, 0xFF000000,
  ];
  static const _fgSwatches = [
    0xFF000000, 0xFF333333, 0xFF5B4636, 0xFF1B3A57, 0xFFBDBDBD, 0xFFD7D7D7, 0xFFE8D9B5, 0xFFFFFFFF,
  ];

  static String _fileName(String path) => path.split(RegExp(r'[\\/]')).last;

  Future<void> _importFont(BuildContext context, NovelReaderSettingsNotifier n) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final picked = await FilePicker.pickFiles(
        dialogTitle: tr('Pilih font (TTF/OTF)'),
        type: FileType.custom,
        allowedExtensions: const ['ttf', 'otf'],
      );
      if (picked.isEmpty) return;
      final f = picked.first;
      final dir = Directory('${(await getApplicationSupportDirectory()).path}/novel_fonts');
      await dir.create(recursive: true);
      final dest = '${dir.path}/${f.name}';
      await f.xFile.saveTo(dest);
      await n.update((x) => x.copyWith(customFontPath: dest));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(trp('Gagal mengimpor font: {e}', {'e': e}))));
    }
  }

  Widget _colorRow(BuildContext context, String label, int? current, List<int> swatches, ValueChanged<int?> onPick) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            SizedBox(width: 110, child: Text(label)),
            Expanded(
              child: Wrap(spacing: 0, runSpacing: 0, children: [
                SwatchButton(
                  label: tr('Otomatis'),
                  selected: current == null,
                  onTap: () => onPick(null),
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: Theme.of(context).colorScheme.outline, width: 2),
                    ),
                    child: Icon(current == null ? Icons.check : Icons.auto_awesome, size: 14),
                  ),
                ),
                for (final c in swatches)
                  SwatchButton(
                    label: trp('Warna {hex}', {'hex': (c & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}),
                    selected: current == c,
                    onTap: () => onPick(c),
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: Color(c),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: Theme.of(context).colorScheme.outline, width: current == c ? 4 : 2),
                      ),
                      child: current == c
                          ? Icon(Icons.check, size: 14, color: ThemeData.estimateBrightnessForColor(Color(c)) == Brightness.dark ? Colors.white : Colors.black)
                          : null,
                    ),
                  ),
              ]),
            ),
          ],
        ),
      );

  Widget _slider(BuildContext context, String label, double value, double min, double max, int divisions,
          ValueChanged<double> onChanged, String display) =>
      Row(
        children: [
          SizedBox(width: 110, child: Text(label)),
          Expanded(
            child: Slider(value: value.clamp(min, max), min: min, max: max, divisions: divisions, onChanged: onChanged),
          ),
          SizedBox(width: 36, child: Text(display, textAlign: TextAlign.end)),
        ],
      );
}

/// Lembar kamus/terjemah untuk teks terpilih.
class LookupSheet extends StatefulWidget {
  const LookupSheet({super.key, required this.text});

  final String text;

  @override
  State<LookupSheet> createState() => _LookupSheetState();
}

class _LookupSheetState extends State<LookupSheet> {
  final _lookup = TextLookup();
  String _target = 'id';
  late Future<LookupResult> _future = _lookup.lookup(widget.text, target: _target);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(widget.text, style: theme.textTheme.titleMedium),
              const SizedBox(height: 12),
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: 'id', label: Text(tr('Ke Indonesia'))),
                  ButtonSegment(value: 'en', label: Text(tr('Ke Inggris'))),
                ],
                selected: {_target},
                onSelectionChanged: (v) => setState(() {
                  _target = v.first;
                  _future = _lookup.lookup(widget.text, target: _target);
                }),
              ),
              const SizedBox(height: 12),
              FutureBuilder<LookupResult>(
                future: _future,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  final r = snap.data;
                  if (r == null || r.isEmpty) {
                    return Text(tr('Tidak ada hasil. Teks mungkin sudah berbahasa itu, atau periksa koneksi internet.'));
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (r.translation != null) ...[
                        Text(_target == 'id' ? 'Terjemahan (Indonesia)' : 'Terjemahan (Inggris)', style: theme.textTheme.labelLarge),
                        const SizedBox(height: 4),
                        SelectableText(r.translation!, style: theme.textTheme.bodyLarge),
                        const SizedBox(height: 16),
                      ],
                      if (r.definitions.isNotEmpty) ...[
                        Text(
                          r.phonetic == null ? tr('Definisi (Inggris)') : '${tr('Definisi (Inggris)')} ${r.phonetic}',
                          style: theme.textTheme.labelLarge,
                        ),
                        const SizedBox(height: 4),
                        for (final d in r.definitions)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Text('• $d'),
                          ),
                      ],
                    ],
                  );
                },
              ),
              const SizedBox(height: 8),
              Text(
                tr('Teks dikirim ke layanan terjemah web (MyMemory, dictionaryapi.dev).'),
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
