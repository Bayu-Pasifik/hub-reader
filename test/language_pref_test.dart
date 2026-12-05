import 'package:flutter_test/flutter_test.dart';
import 'package:hub_reader/state/source_settings_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('belum memilih bahasa = bahasa perangkat, bukan Semua', () {
    expect(readLanguagePref(null), defaultSourceLanguage());
    expect(readLanguagePref(null), isNotNull);
  });

  test('pilihan Semua yang disimpan tetap Semua', () {
    expect(readLanguagePref(allLanguagesMarker), isNull);
  });

  test('bahasa yang dipilih dipakai apa adanya', () {
    expect(readLanguagePref('id'), 'id');
    expect(readLanguagePref('en'), 'en');
  });
}
