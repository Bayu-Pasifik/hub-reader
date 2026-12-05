import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hub_reader/state/core_providers.dart';
import 'package:hub_reader/state/reader_settings_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late ProviderContainer container;
  late SharedPreferences prefs;

  Future<void> boot([Map<String, Object> initial = const {}]) async {
    SharedPreferences.setMockInitialValues(initial);
    prefs = await SharedPreferences.getInstance();
    container = ProviderContainer(overrides: [sharedPreferencesProvider.overrideWithValue(prefs)]);
    addTearDown(container.dispose);
  }

  test('cleanName merapikan spasi dan memotong panjang', () {
    expect(ReaderProfilesNotifier.cleanName('  Webtoon   malam  '), 'Webtoon malam');
    expect(ReaderProfilesNotifier.cleanName('x' * 80).length, ReaderProfilesNotifier.maxNameLength);
    expect(ReaderProfilesNotifier.cleanName('   '), '');
  });

  test('profil disimpan, dibaca ulang, ditimpa, dan dihapus', () async {
    await boot();
    final n = container.read(readerProfilesProvider.notifier);
    const profile = SeriesReaderOverride(mode: ReaderMode.webtoon, grayscale: true, dim: 0.3);
    expect(await n.save('  Webtoon malam ', profile), isTrue);
    expect(container.read(readerProfilesProvider).keys, ['Webtoon malam']);

    // Dibaca ulang dari penyimpanan.
    final again = ProviderContainer(overrides: [sharedPreferencesProvider.overrideWithValue(prefs)]);
    addTearDown(again.dispose);
    final loaded = again.read(readerProfilesProvider)['Webtoon malam']!;
    expect(loaded.mode, ReaderMode.webtoon);
    expect(loaded.grayscale, isTrue);
    expect(loaded.dim, 0.3);

    // Menimpa nama yang sama tidak menambah jumlah.
    await n.save('Webtoon malam', const SeriesReaderOverride(mode: ReaderMode.pagedRtl));
    expect(container.read(readerProfilesProvider).length, 1);
    expect(container.read(readerProfilesProvider)['Webtoon malam']!.mode, ReaderMode.pagedRtl);

    await n.remove('Webtoon malam');
    expect(container.read(readerProfilesProvider), isEmpty);
  });

  test('nama kosong ditolak dan jumlah profil dibatasi', () async {
    await boot();
    final n = container.read(readerProfilesProvider.notifier);
    expect(await n.save('   ', const SeriesReaderOverride()), isFalse);
    for (var i = 0; i < ReaderProfilesNotifier.maxProfiles; i++) {
      expect(await n.save('p$i', const SeriesReaderOverride()), isTrue);
    }
    expect(await n.save('lebih', const SeriesReaderOverride()), isFalse);
    // Menimpa yang sudah ada tetap boleh saat penuh.
    expect(await n.save('p0', const SeriesReaderOverride(grayscale: true)), isTrue);
  });
}
