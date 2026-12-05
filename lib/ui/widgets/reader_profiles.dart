import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/strings.dart';
import '../../state/reader_settings_provider.dart';

/// Dialog profil baca: terapkan profil ke seri ini, hapus, atau simpan
/// pengaturan yang sedang berlaku sebagai profil baru.
Future<void> showReaderProfiles(BuildContext context, WidgetRef ref, String seriesKey) => showDialog<void>(
      context: context,
      builder: (_) => _ProfilesDialog(seriesKey: seriesKey, outerRef: ref),
    );

class _ProfilesDialog extends ConsumerWidget {
  const _ProfilesDialog({required this.seriesKey, required this.outerRef});

  final String seriesKey;
  final WidgetRef outerRef;

  Future<void> _saveCurrent(BuildContext context, WidgetRef ref) async {
    final effective = ref.read(effectiveReaderProvider(seriesKey));
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Simpan sebagai profil')),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: ReaderProfilesNotifier.maxNameLength,
          decoration: InputDecoration(hintText: tr('Nama profil, mis. Webtoon malam')),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Batal'))),
          FilledButton(onPressed: () => Navigator.pop(context, controller.text), child: Text(tr('Simpan'))),
        ],
      ),
    );
    if (name == null) return;
    final ok = await ref
        .read(readerProfilesProvider.notifier)
        .save(name, SeriesReaderOverride.snapshot(effective.mode, effective.display));
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Nama profil kosong atau batas profil tercapai'))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profiles = ref.watch(readerProfilesProvider);
    return AlertDialog(
      title: Text(tr('Profil baca')),
      contentPadding: const EdgeInsets.only(top: 12),
      content: SizedBox(
        width: double.maxFinite,
        child: ListView(
          shrinkWrap: true,
          children: [
            if (profiles.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
                child: Text(tr('Belum ada profil. Atur pembaca sesuai selera lalu simpan sebagai profil.')),
              ),
            for (final e in profiles.entries)
              ListTile(
                leading: const Icon(Icons.tune),
                title: Text(e.key),
                subtitle: Text(tr(e.value.mode?.label ?? 'Mode baca')),
                onTap: () {
                  ref.read(seriesReaderOverridesProvider.notifier).set(seriesKey, e.value);
                  Navigator.pop(context);
                },
                trailing: IconButton(
                  tooltip: tr('Hapus profil'),
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => ref.read(readerProfilesProvider.notifier).remove(e.key),
                ),
              ),
            ListTile(
              leading: const Icon(Icons.add),
              title: Text(tr('Simpan pengaturan sekarang sebagai profil')),
              onTap: () => _saveCurrent(context, ref),
            ),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Tutup')))],
    );
  }
}
