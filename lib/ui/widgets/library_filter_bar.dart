import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/strings.dart';
import '../../state/source_library_providers.dart';

/// Baris chip filter yang sedang aktif di tab Favorit; ketuk chip untuk
/// melepas filternya tanpa membuka sheet. Kosong bila tidak ada filter.
class LibraryFilterBar extends ConsumerWidget {
  const LibraryFilterBar({super.key, required this.category});

  /// Tab yang sedang dibuka; null = tab "Semua".
  final String? category;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final global = ref.watch(libraryViewProvider);
    final catViews = ref.watch(libraryCategoryViewsProvider);
    final cat = category;
    final perCategory = cat != null && catViews.containsKey(cat);
    final view = perCategory ? catViews[cat]! : global;
    final filters = libraryActiveFilters(view);
    if (filters.isEmpty) return const SizedBox.shrink();

    void apply(LibraryView v) {
      if (perCategory) {
        ref.read(libraryCategoryViewsProvider.notifier).set(cat, v);
      } else {
        ref.read(libraryViewProvider.notifier).set(
              kind: v.kind,
              unreadOnly: v.unreadOnly,
              downloadedOnly: v.downloadedOnly,
              startedOnly: v.startedOnly,
              unstartedOnly: v.unstartedOnly,
              trackedOnly: v.trackedOnly,
              trackStatus: v.trackStatus,
              tag: v.tag,
            );
      }
    }

    return SizedBox(
      height: 48,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        itemCount: filters.length + 1,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (_, i) {
          if (i == filters.length) {
            return ActionChip(
              avatar: const Icon(Icons.filter_alt_off, size: 16),
              label: Text(tr('Reset filter')),
              onPressed: () => apply(_clearAll(view)),
            );
          }
          final f = filters[i];
          return InputChip(
            label: Text(f.label),
            onPressed: () => apply(f.cleared),
            onDeleted: () => apply(f.cleared),
            deleteButtonTooltipMessage: tr('Lepas filter'),
          );
        },
      ),
    );
  }

  static LibraryView _clearAll(LibraryView v) => copyLibraryView(
        v,
        kind: LibraryKind.all,
        unreadOnly: false,
        downloadedOnly: false,
        startedOnly: false,
        unstartedOnly: false,
        trackedOnly: false,
        trackStatus: '',
        tag: '',
      );
}
