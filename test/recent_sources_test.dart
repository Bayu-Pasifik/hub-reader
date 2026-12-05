import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hub_reader/state/core_providers.dart';
import 'package:hub_reader/state/pinned_sources_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> _container([Map<String, Object> initial = const {}]) async {
  SharedPreferences.setMockInitialValues(initial);
  final prefs = await SharedPreferences.getInstance();
  final c = ProviderContainer(overrides: [sharedPreferencesProvider.overrideWithValue(prefs)]);
  addTearDown(c.dispose);
  return c;
}

void main() {
  group('recent sources', () {
    test('newest first, no duplicates, capped', () async {
      final c = await _container();
      final n = c.read(recentComicSourcesProvider.notifier);
      for (final id in ['a', 'b', 'c', 'd', 'e']) {
        await n.touch(id);
      }
      expect(c.read(recentComicSourcesProvider), ['e', 'd', 'c', 'b']);
      await n.touch('c');
      expect(c.read(recentComicSourcesProvider), ['c', 'e', 'd', 'b']);
    });

    test('persists across containers', () async {
      final c = await _container();
      await c.read(recentComicSourcesProvider.notifier).touch('x');
      final prefs = c.read(sharedPreferencesProvider);
      final c2 = ProviderContainer(overrides: [sharedPreferencesProvider.overrideWithValue(prefs)]);
      addTearDown(c2.dispose);
      expect(c2.read(recentComicSourcesProvider), ['x']);
    });
  });

  group('recent searches', () {
    test('trims, ignores blank, dedupes case-insensitively, caps at 8', () async {
      final c = await _container();
      final n = c.read(recentComicSearchesProvider.notifier);
      await n.add('   ');
      expect(c.read(recentComicSearchesProvider), isEmpty);
      await n.add(' Solo ');
      await n.add('solo');
      expect(c.read(recentComicSearchesProvider), ['solo']);
      for (var i = 0; i < 10; i++) {
        await n.add('q$i');
      }
      final list = c.read(recentComicSearchesProvider);
      expect(list.length, 8);
      expect(list.first, 'q9');
    });

    test('remove and clear', () async {
      final c = await _container();
      final n = c.read(recentComicSearchesProvider.notifier);
      await n.add('a');
      await n.add('b');
      await n.remove('a');
      expect(c.read(recentComicSearchesProvider), ['b']);
      await n.clear();
      expect(c.read(recentComicSearchesProvider), isEmpty);
    });
  });
}
