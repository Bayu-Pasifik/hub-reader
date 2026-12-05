import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hub_reader/state/core_providers.dart';
import 'package:hub_reader/state/source_library_providers.dart';
import 'package:hub_reader/ui/theme/neo_brutal.dart';
import 'package:hub_reader/ui/widgets/library_filter_bar.dart';
import 'package:hub_reader/ui/widgets/reader_profiles.dart';
import 'package:hub_reader/ui/widgets/reader_settings_sheet.dart';
import 'package:hub_reader/ui/widgets/reading_goal_card.dart';
import 'package:hub_reader/ui/widgets/series_card.dart';
import 'package:hub_reader/ui/widgets/swipe_chapter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Layar sempit (360dp) + font sistem sangat besar: tidak boleh ada overflow.
Future<void> pumpScaled(WidgetTester tester, Widget home, double scale) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    child: MaterialApp(
      theme: NeoBrutal.build(accent: Colors.indigo, brightness: Brightness.light, transitions: const PageTransitionsTheme()),
      builder: (context, child) =>
          MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
      home: home,
    ),
  ));
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  for (final scale in [2.0, 3.0]) {
    group('skala font ${scale}x tanpa overflow', () {
      testWidgets('SeriesCard', (tester) async {
        await pumpScaled(
          tester,
          Scaffold(
            body: Center(
              child: SeriesCard(title: 'Judul yang cukup panjang untuk dua baris', subtitle: 'Bab 1100', coverUrl: null, width: 120, onTap: () {}),
            ),
          ),
          scale,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('ReadingGoalCard', (tester) async {
        await pumpScaled(tester, const Scaffold(body: SingleChildScrollView(child: ReadingGoalCard(secondsToday: 900))), scale);
        expect(tester.takeException(), isNull);
      });

      testWidgets('SwipeChapter pada ListTile', (tester) async {
        await pumpScaled(
          tester,
          Scaffold(
            body: SwipeChapter(
              id: 'c1',
              done: false,
              onToggleRead: () {},
              child: const ListTile(title: Text('Chapter 1 – judul bab yang sangat panjang sekali'), subtitle: Text('23 hari lalu')),
            ),
          ),
          scale,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('LibraryFilterBar dengan banyak chip', (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final container = ProviderContainer(overrides: [sharedPreferencesProvider.overrideWithValue(prefs)]);
        addTearDown(container.dispose);
        await container.read(libraryViewProvider.notifier).set(unreadOnly: true, downloadedOnly: true);
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            builder: (context, child) =>
                MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
            home: const Scaffold(body: LibraryFilterBar(category: null)),
          ),
        ));
        expect(tester.takeException(), isNull);
      });

      testWidgets('dialog Profil baca', (tester) async {
        await pumpScaled(
          tester,
          Scaffold(
            body: Consumer(
              builder: (context, ref, _) => TextButton(onPressed: () => showReaderProfiles(context, ref, 'k'), child: const Text('buka')),
            ),
          ),
          scale,
        );
        await tester.tap(find.text('buka'));
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('Profil baca'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('lembar pengaturan pembaca', (tester) async {
        await pumpScaled(
          tester,
          Scaffold(body: Builder(builder: (context) => TextButton(onPressed: () => showReaderSettingsSheet(context, 'k'), child: const Text('buka')))),
          scale,
        );
        await tester.tap(find.text('buka'));
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.takeException(), isNull);
      });
    });
  }
}
