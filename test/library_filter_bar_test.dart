import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hub_reader/state/core_providers.dart';
import 'package:hub_reader/state/source_library_providers.dart';
import 'package:hub_reader/ui/widgets/library_filter_bar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('libraryActiveFilters hanya memuat filter aktif dan melepasnya satu per satu', () {
    expect(libraryActiveFilters(defaultLibraryView), isEmpty);
    final v = copyLibraryView(defaultLibraryView, kind: LibraryKind.novel, unreadOnly: true, tag: 'Aksi');
    final filters = libraryActiveFilters(v);
    expect(filters.map((f) => f.label), ['Novel', 'Ada bab baru', 'Tag: Aksi']);
    // Melepas "Novel" tidak menyentuh filter lain.
    expect(filters.first.cleared.kind, LibraryKind.all);
    expect(filters.first.cleared.unreadOnly, isTrue);
    expect(filters.first.cleared.tag, 'Aksi');
    // Mengurutkan bukan filter.
    expect(libraryActiveFilters(copyLibraryView(defaultLibraryView)), isEmpty);
  });

  testWidgets('chip filter tampil dan ketuk melepasnya', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(overrides: [sharedPreferencesProvider.overrideWithValue(prefs)]);
    addTearDown(container.dispose);
    await container.read(libraryViewProvider.notifier).set(unreadOnly: true, downloadedOnly: true);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: Scaffold(body: LibraryFilterBar(category: null))),
    ));
    expect(find.text('Ada bab baru'), findsOneWidget);
    expect(find.text('Sudah diunduh'), findsOneWidget);

    await tester.tap(find.text('Ada bab baru'));
    await tester.pump();
    expect(container.read(libraryViewProvider).unreadOnly, isFalse);
    expect(container.read(libraryViewProvider).downloadedOnly, isTrue);

    await tester.tap(find.text('Reset filter'));
    await tester.pump();
    expect(libraryActiveFilters(container.read(libraryViewProvider)), isEmpty);
    expect(find.byType(InputChip), findsNothing);
  });
}
