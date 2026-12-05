import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core_providers.dart' show sharedPreferencesProvider;

/// Id sumber yang disematkan pengguna (tampil di bagian "Disematkan" paling atas).
class PinnedSourcesNotifier extends Notifier<Set<String>> {
  PinnedSourcesNotifier(this._key);

  final String _key;

  @override
  Set<String> build() => (ref.watch(sharedPreferencesProvider).getStringList(_key) ?? const []).toSet();

  Future<void> toggle(String id) async {
    final next = {...state};
    if (!next.remove(id)) next.add(id);
    state = next;
    await ref.read(sharedPreferencesProvider).setStringList(_key, next.toList());
  }
}

final pinnedComicSourcesProvider =
    NotifierProvider<PinnedSourcesNotifier, Set<String>>(() => PinnedSourcesNotifier('sources.pinned.v1'));

final pinnedNovelSourcesProvider =
    NotifierProvider<PinnedSourcesNotifier, Set<String>>(() => PinnedSourcesNotifier('novels.pinned.v1'));

/// Sumber yang terakhir dibuka (terbaru di depan), tampil di bagian "Terakhir dipakai".
class RecentSourcesNotifier extends Notifier<List<String>> {
  RecentSourcesNotifier(this._key);

  static const maxEntries = 4;

  final String _key;

  @override
  List<String> build() => ref.watch(sharedPreferencesProvider).getStringList(_key) ?? const [];

  Future<void> touch(String id) async {
    if (state.firstOrNull == id) return;
    final next = [id, ...state.where((e) => e != id)].take(maxEntries).toList();
    state = next;
    await ref.read(sharedPreferencesProvider).setStringList(_key, next);
  }
}

final recentComicSourcesProvider =
    NotifierProvider<RecentSourcesNotifier, List<String>>(() => RecentSourcesNotifier('sources.recent.v1'));

/// Kata kunci pencarian terakhir (terbaru di depan), untuk jalan pintas di layar cari.
class RecentQueriesNotifier extends Notifier<List<String>> {
  RecentQueriesNotifier(this._key);

  static const maxEntries = 8;

  final String _key;

  @override
  List<String> build() => ref.watch(sharedPreferencesProvider).getStringList(_key) ?? const [];

  Future<void> add(String query) async {
    final q = query.trim();
    if (q.isEmpty) return;
    final next = [q, ...state.where((e) => e.toLowerCase() != q.toLowerCase())].take(maxEntries).toList();
    state = next;
    await ref.read(sharedPreferencesProvider).setStringList(_key, next);
  }

  Future<void> remove(String query) async {
    state = [...state.where((e) => e != query)];
    await ref.read(sharedPreferencesProvider).setStringList(_key, state);
  }

  Future<void> clear() async {
    state = const [];
    await ref.read(sharedPreferencesProvider).remove(_key);
  }
}

final recentComicSearchesProvider =
    NotifierProvider<RecentQueriesNotifier, List<String>>(() => RecentQueriesNotifier('comics.searches.v1'));
