import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hub_reader/sources/models.dart';
import 'package:hub_reader/sources/source.dart';
import 'package:hub_reader/state/core_providers.dart';
import 'package:hub_reader/state/source_providers.dart';
import 'package:hub_reader/ui/screens/sources/source_reader_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Regresi v3.6.1: di layar penuh, app bar dan bilah bawah harus benar-benar hilang.
const _reader = SourceReaderScreen(sourceId: 'x', mangaUrl: '/m', chapterUrl: '/c');

Future<void> pumpApp(WidgetTester tester, Widget home) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(overrides: [
    sharedPreferencesProvider.overrideWithValue(prefs),
    sourceProvider.overrideWith((ref, id) => _FakeSource()),
  ]);
  // Container tetap hidup sampai tes selesai: pembaca menjadwalkan pembersihan unduhan 1 dtk setelah ditutup.
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(container: container, child: MaterialApp(home: home)));
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('pembaca komik: layar penuh menyembunyikan app bar, tombol keluar mengembalikannya', (tester) async {
    await pumpApp(tester, _reader);

    expect(find.byType(AppBar), findsOneWidget);
    expect(find.byTooltip('Layar penuh'), findsOneWidget);

    await tester.tap(find.byTooltip('Layar penuh'));
    await tester.pump();
    expect(find.byType(AppBar), findsNothing);
    expect(find.byTooltip('Keluar layar penuh'), findsOneWidget);

    await tester.tap(find.byTooltip('Keluar layar penuh'));
    await tester.pump();
    expect(find.byType(AppBar), findsOneWidget);
    expect(find.byTooltip('Keluar layar penuh'), findsNothing);
    await closeReader(tester);
  });

  testWidgets('pembaca komik: tombol kembali sistem keluar dari layar penuh dulu', (tester) async {
    await pumpApp(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _reader)),
          child: const Text('buka'),
        ),
      ),
    );
    expect(find.text('buka'), findsOneWidget);
    await tester.tap(find.text('buka'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byTooltip('Layar penuh'));
    await tester.pump();
    expect(find.byType(AppBar), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 500));
    // Masih di pembaca (hanya keluar layar penuh), bukan kembali ke halaman awal.
    expect(find.byType(AppBar), findsOneWidget);
    expect(find.text('buka'), findsNothing);
    await closeReader(tester);
  });
}

/// Sumber palsu: halaman tidak pernah selesai dimuat, cukup untuk menguji kerangka pembaca.
class _FakeSource extends MangaSource {
  @override
  String get id => 'x';
  @override
  String get name => 'x';
  @override
  String get lang => 'id';
  @override
  String get baseUrl => 'https://x.test';
  @override
  ContentWarning get contentWarning => ContentWarning.safe;

  @override
  Future<MangaPage> popular(int page) async => const MangaPage([], hasNextPage: false);
  @override
  Future<MangaPage> latest(int page) => popular(page);
  @override
  Future<MangaPage> search(int page, String query, {FilterValues filters = FilterValues.empty}) => popular(page);
  @override
  Future<SourceMangaDetails> details(String mangaUrl) => Completer<SourceMangaDetails>().future;
  @override
  Future<List<String>> pages(SourceChapter chapter) => Completer<List<String>>().future;
  @override
  Map<String, String> imageHeaders({String? referer}) => const {};
}

/// Bongkar pembaca lalu tunggu timer pembersihan unduhan (1 dtk); container masih hidup.
Future<void> closeReader(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(minutes: 10));
}
