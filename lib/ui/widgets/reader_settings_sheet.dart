import 'reader_profiles.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/reader_settings_provider.dart';
import '../../core/i18n/strings.dart';
import 'brightness_strip.dart';
import '../../core/platform/reader_bridge.dart' show ReaderOrientation;

/// Lembar pengaturan reader komik: mode, potong tepi, filter warna.
///
/// Mode dan potong tepi bisa disimpan khusus untuk seri [seriesKey]; filter
/// warna selalu berlaku umum.
Future<void> showReaderSettingsSheet(BuildContext context, String seriesKey) => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _ReaderSettingsSheet(seriesKey: seriesKey),
    );

/// Pratinjau layar: zona kiri/kanan berlabel "Maju" / "Mundur".
class _TapZonePreview extends StatelessWidget {
  const _TapZonePreview({required this.zones, required this.rtl});

  final TapZones zones;
  final bool rtl;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Titik uji di tengah tiap zona; lebar 1 supaya x = pecahan layar.
    final edge = zones.layout.zone;
    final leftForward = zones.resolve(edge / 2, 1, rtl: rtl) ?? false;
    Widget zone(bool forward) => Expanded(
          flex: (edge * 100).round(),
          child: ColoredBox(
            color: (forward ? scheme.primaryContainer : scheme.tertiaryContainer),
            child: Center(
              child: Text(
                forward ? tr('Maju') : tr('Mundur'),
                style: TextStyle(
                  fontSize: 12,
                  color: forward ? scheme.onPrimaryContainer : scheme.onTertiaryContainer,
                ),
              ),
            ),
          ),
        );
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        height: 72,
        child: Row(
          children: [
            zone(leftForward),
            if (edge < 0.5)
              Expanded(
                flex: ((1 - 2 * edge) * 100).round(),
                child: ColoredBox(color: scheme.surfaceContainerHighest),
              ),
            zone(!leftForward),
          ],
        ),
      ),
    );
  }
}

class _ReaderSettingsSheet extends ConsumerWidget {
  const _ReaderSettingsSheet({required this.seriesKey});

  final String seriesKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final effective = ref.watch(effectiveReaderProvider(seriesKey));
    final global = ref.watch(readerDisplayProvider);
    final override = ref.watch(seriesReaderOverridesProvider)[seriesKey];
    final perSeries = override != null;
    final tapZones = ref.watch(tapZonesProvider);
    final autoSpeed = ref.watch(webtoonAutoScrollSpeedProvider);
    final theme = Theme.of(context);

    void setMode(ReaderMode mode) {
      if (perSeries) {
        ref.read(seriesReaderOverridesProvider.notifier).set(seriesKey, override.withMode(mode));
      } else {
        ref.read(readerModeProvider.notifier).set(mode);
      }
    }

    // Tampilan yang bisa per seri (potong tepi, orientasi, filter warna, efek pindah):
    // disimpan ke seri ini bila "Khusus seri ini" aktif, kalau tidak ke pengaturan umum.
    void editDisplay(ReaderDisplay Function(ReaderDisplay d) change) {
      if (perSeries) {
        ref.read(seriesReaderOverridesProvider.notifier).set(seriesKey, override.withDisplay(change(effective.display)));
      } else {
        ref.read(readerDisplayProvider.notifier).set(change(global));
      }
    }

    void setPerSeries(bool on) => ref.read(seriesReaderOverridesProvider.notifier).set(
          seriesKey,
          // Mulai dari pengaturan yang sedang berlaku, supaya tidak berubah tiba-tiba.
          on ? SeriesReaderOverride.snapshot(effective.mode, effective.display) : null,
        );

    // Pengaturan yang selalu berlaku umum.
    void setDisplay(ReaderDisplay value) => ref.read(readerDisplayProvider.notifier).set(value);
    final shown = effective.display;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwitchListTile(
              title: Text(tr('Khusus seri ini')),
              subtitle: Text(
                perSeries
                    ? tr('Mode, potong tepi, orientasi, efek pindah & filter warna disimpan untuk seri ini')
                    : tr('Mengikuti pengaturan umum'),
              ),
              value: perSeries,
              onChanged: setPerSeries,
            ),
            ListTile(
              leading: const Icon(Icons.tune),
              title: Text(tr('Profil baca')),
              subtitle: Text(tr('Terapkan atau simpan kumpulan pengaturan')),
              onTap: () => showReaderProfiles(context, ref, seriesKey),
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text(tr('Mode baca'), style: theme.textTheme.titleSmall),
            ),
            RadioGroup<ReaderMode>(
              groupValue: effective.mode,
              onChanged: (m) {
                if (m != null) setMode(m);
              },
              child: Column(
                children: [
                  for (final m in ReaderMode.values) RadioListTile<ReaderMode>(value: m, title: Text(tr(m.label))),
                ],
              ),
            ),
            SwitchListTile(
              title: Text(tr('Potong tepi kosong')),
              subtitle: Text(
                effective.mode.isPaged
                    ? tr('Buang margin putih/hitam di sekeliling halaman')
                    : tr('Mode webtoon: hanya margin kiri dan kanan'),
              ),
              value: shown.cropBorders,
              onChanged: (v) => editDisplay((d) => d.copyWith(cropBorders: v)),
            ),
            SwitchListTile(
              title: Text(tr('Dua halaman (tablet landscape)')),
              subtitle: Text(tr('Per halaman: tampilkan dua halaman berdampingan di layar lebar')),
              value: global.spread,
              onChanged: (v) => setDisplay(global.copyWith(spread: v)),
            ),
            ListTile(
              title: Text(tr('Efek pindah halaman')),
              subtitle: Text(tr('Mode per halaman')),
              trailing: _SideDropdown<PageTransitionStyle>(
                value: shown.transition,
                onChanged: (v) {
                  if (v != null) editDisplay((d) => d.copyWith(transition: v));
                },
                items: [
                  for (final t in PageTransitionStyle.values) DropdownMenuItem(value: t, child: Text(tr(t.label))),
                ],
              ),
            ),
            SwitchListTile(
              title: Text(tr('Zoom ketuk dua kali')),
              subtitle: Text(tr('Ketuk dua kali untuk memperbesar. Ketuk pinggir jadi sedikit tertunda')),
              value: global.doubleTapZoom,
              onChanged: (v) => setDisplay(global.copyWith(doubleTapZoom: v)),
            ),
            SwitchListTile(
              title: Text(tr('Lanjut bab otomatis')),
              subtitle: Text(tr('Tarik/geser melewati akhir bab untuk lanjut. Mati: pakai tombol saja')),
              value: global.autoNext,
              onChanged: (v) => setDisplay(global.copyWith(autoNext: v)),
            ),
            ListTile(
              title: Text(tr('Pra-muat halaman')),
              subtitle: Text(tr('Mode per halaman: halaman di depan dimuat lebih dulu')),
              trailing: _SideDropdown<int>(
                value: global.preload,
                onChanged: (v) {
                  if (v != null) setDisplay(global.copyWith(preload: v));
                },
                items: [
                  for (final n in const [0, 1, 2, 3, 4, 6]) DropdownMenuItem(value: n, child: Text('$n')),
                ],
              ),
            ),
            ListTile(
              title: Text(tr('Orientasi layar')),
              trailing: _SideDropdown<ReaderOrientation>(
                value: shown.orientation,
                onChanged: (v) {
                  if (v != null) editDisplay((d) => d.copyWith(orientation: v));
                },
                items: [
                  for (final o in ReaderOrientation.values) DropdownMenuItem(value: o, child: Text(o.label)),
                ],
              ),
            ),
            SwitchListTile(
              title: Text(tr('Layar tetap menyala')),
              subtitle: Text(tr('Cegah layar mati saat membaca')),
              value: global.keepScreenOn,
              onChanged: (v) => setDisplay(global.copyWith(keepScreenOn: v)),
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(tr('Gulir otomatis (webtoon)'), style: theme.textTheme.titleSmall),
            ),
            ListTile(
              title: Text(tr('Kecepatan')),
              trailing: Text('${autoSpeed.round()} ${tr('dp/dtk')}'),
            ),
            Slider(
              value: autoSpeed,
              min: autoScrollMin,
              max: autoScrollMax,
              divisions: 19,
              label: '${autoSpeed.round()}',
              onChanged: (v) => ref.read(webtoonAutoScrollSpeedProvider.notifier).set(v),
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text(tr('Zona ketuk'), style: theme.textTheme.titleSmall),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                tr('Ketuk pinggir layar untuk pindah halaman (mode per halaman).'),
                style: theme.textTheme.bodySmall,
              ),
            ),
            RadioGroup<TapZoneLayout>(
              groupValue: tapZones.layout,
              onChanged: (l) {
                if (l != null) ref.read(tapZonesProvider.notifier).set(tapZones.copyWith(layout: l));
              },
              child: Column(
                children: [
                  for (final l in TapZoneLayout.values) RadioListTile<TapZoneLayout>(value: l, title: Text(tr(l.label))),
                ],
              ),
            ),
            if (tapZones.layout != TapZoneLayout.off) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: _TapZonePreview(
                  zones: tapZones,
                  rtl: effective.mode == ReaderMode.pagedRtl,
                ),
              ),
              SwitchListTile(
                title: Text(tr('Tukar kiri / kanan')),
                subtitle: Text(tr('Ketuk kiri maju, ketuk kanan mundur')),
                value: tapZones.swap,
                onChanged: (v) => ref.read(tapZonesProvider.notifier).set(tapZones.copyWith(swap: v)),
              ),
            ],
            const Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text(tr('Filter warna'), style: theme.textTheme.titleSmall),
            ),
            SwitchListTile(
              title: Text(tr('Hitam putih')),
              value: shown.grayscale,
              onChanged: (v) => editDisplay((d) => d.copyWith(grayscale: v)),
            ),
            SwitchListTile(
              title: Text(tr('Balik warna')),
              subtitle: Text(tr('Halaman putih jadi gelap untuk baca malam')),
              value: shown.invert,
              onChanged: (v) => editDisplay((d) => d.copyWith(invert: v)),
            ),
            ListTile(
              title: Text(tr('Kecerahan layar')),
              trailing: Text(global.brightness <= 0 ? tr('Sistem') : '${(global.brightness * 100).round()}%'),
            ),
            Slider(
              value: global.brightness,
              max: 1,
              divisions: 20,
              label: global.brightness <= 0 ? tr('Sistem') : '${(global.brightness * 100).round()}%',
              onChanged: (v) => setDisplay(global.copyWith(brightness: v < 0.05 ? 0 : v)),
            ),
            SwitchListTile(
              title: Text(tr('Gestur kecerahan')),
              subtitle: Text(brightnessGestureHint()),
              value: global.brightnessGesture,
              onChanged: (v) => setDisplay(global.copyWith(brightnessGesture: v)),
            ),
            ListTile(
              title: Text(tr('Redupkan')),
              trailing: Text('${(shown.dim * 100).round()}%'),
            ),
            Slider(
              value: shown.dim,
              max: 0.8,
              divisions: 16,
              label: '${(shown.dim * 100).round()}%',
              onChanged: (v) => editDisplay((d) => d.copyWith(dim: v)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dropdown di sisi kanan ListTile. Lebarnya dibatasi supaya di font sistem besar
/// tidak memakan seluruh lebar tile (judul tidak kebagian ruang -> error layout).
class _SideDropdown<T> extends StatelessWidget {
  const _SideDropdown({required this.value, required this.onChanged, required this.items});

  final T value;
  final ValueChanged<T?> onChanged;
  final List<DropdownMenuItem<T>> items;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 150),
        child: DropdownButton<T>(isExpanded: true, value: value, onChanged: onChanged, items: items),
      );
}
