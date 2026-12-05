import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hub_reader/novels/novel_models.dart';
import 'package:hub_reader/novels/novel_source.dart';
import 'package:hub_reader/state/core_providers.dart';
import 'package:hub_reader/state/novel_providers.dart';
import 'package:hub_reader/ui/screens/novels/novel_reader_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Regresi v3.6.1: layar penuh di pembaca novel harus menggeser bilah atas dan bawah keluar layar.
void main() {
  testWidgets('pembaca novel: layar penuh menyembunyikan bilah atas dan bawah', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      novelSourceProvider.overrideWith((ref, id) => Completer<NovelSource>().future),
      novelDetailsProvider.overrideWith((ref, key) => Completer<NovelDetails>().future),
      novelChapterPageProvider.overrideWith((ref, key) => Completer<List<NovelChapter>>().future),
      novelChapterProvider.overrideWith((ref, key) async => '<p>Halo dunia</p>'),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: NovelReaderScreen(pluginId: 'p', novelPath: '/n', chapterPath: '/c')),
    ));
    await tester.pump(const Duration(milliseconds: 400));

    List<double> tops() =>
        tester.widgetList<AnimatedPositioned>(find.byType(AnimatedPositioned)).map((p) => p.top ?? p.bottom ?? 0).toList();
    // Bilah tampil: tidak ada yang digeser keluar.
    expect(tops().where((t) => t < 0), isEmpty);

    await tester.tap(find.byTooltip('Layar penuh'));
    await tester.pump(const Duration(milliseconds: 400));
    // Bilah atas dan bawah sama-sama digeser keluar layar.
    expect(tops().where((t) => t <= -400).length, greaterThanOrEqualTo(2));
    expect(find.byTooltip('Keluar layar penuh'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 10));
  });
}
