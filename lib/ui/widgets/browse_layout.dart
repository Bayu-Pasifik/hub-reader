import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/strings.dart';
import '../../state/browse_layout_provider.dart';
import '../theme/neo_brutal.dart';
import 'layout.dart';
import 'source_widgets.dart';

/// Satu judul di halaman jelajah, lepas dari jenisnya (komik atau novel).
class BrowseItem {
  const BrowseItem({required this.title, required this.cover, required this.onTap, this.heroTag});

  final String title;
  final String? cover;
  final VoidCallback onTap;
  final String? heroTag;
}

/// Satu baris untuk mode satu kolom (daftar, daftar ringkas, kartu lebar).
Widget _singleColumnRow(BuildContext context, BrowseDisplay display, BrowseItem item, Map<String, String> headers) {
  final theme = Theme.of(context);
  switch (display) {
    case BrowseDisplay.denseList:
      return ListTile(
        onTap: item.onTap,
        dense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        leading: SourceCover(url: item.cover, headers: headers, width: 40, heroTag: item.heroTag),
        title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      );
    case BrowseDisplay.wideCard:
      return _card(
        context,
        child: InkWell(
          onTap: item.onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              spacing: 16,
              children: [
                SourceCover(url: item.cover, headers: headers, width: 96, heroTag: item.heroTag),
                Expanded(
                  child: Text(
                    item.title,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                const Icon(Icons.chevron_right),
              ],
            ),
          ),
        ),
      );
    default:
      // Kartu bergaris + bayangan, sama seperti daftar sumber.
      return _card(
        context,
        child: ListTile(
          onTap: item.onTap,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          leading: SourceCover(url: item.cover, headers: headers, width: 56, heroTag: item.heroTag),
          title: Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis),
        ),
      );
  }
}

/// Daftar judul jelajah sebagai sliver: grid, grid ringkas, sampul saja, atau mode satu kolom.
class BrowseSliver extends StatelessWidget {
  const BrowseSliver({
    super.key,
    required this.layout,
    required this.itemCount,
    required this.itemAt,
    required this.headers,
  });

  final BrowseLayout layout;
  final int itemCount;
  final BrowseItem Function(int index) itemAt;
  final Map<String, String> headers;

  @override
  Widget build(BuildContext context) {
    final display = layout.display;
    if (display.isSingleColumn) {
      final dense = display == BrowseDisplay.denseList;
      return SliverPadding(
        padding: EdgeInsets.symmetric(vertical: dense ? 4 : 8),
        sliver: dense
            ? SliverList.separated(
                itemCount: itemCount,
                separatorBuilder: (_, __) => const Divider(height: 1, thickness: 1, indent: 16, endIndent: 16),
                itemBuilder: (context, i) => _singleColumnRow(context, display, itemAt(i), headers),
              )
            : SliverList.builder(
                itemCount: itemCount,
                itemBuilder: (context, i) => _singleColumnRow(context, display, itemAt(i), headers),
              ),
      );
    }

    final scale = MediaQuery.textScalerOf(context).scale(1);
    final isGrid = display == BrowseDisplay.grid;
    return SliverPadding(
      padding: const EdgeInsets.all(12),
      sliver: SliverGrid.builder(
        gridDelegate: isGrid
            ? TextScaledGridDelegate(textScale: scale, columns: layout.columns)
            // Tanpa blok teks di bawah sampul: judul (bila ada) menumpuk di atas sampul 3:4.
            : TextScaledGridDelegate(
                maxCrossAxisExtent: 120,
                aspectRatio: 3 / 4,
                textBlockHeight: 0,
                columns: layout.columns,
              ),
        itemCount: itemCount,
        itemBuilder: (context, i) => _BrowseTile(item: itemAt(i), headers: headers, display: display),
      ),
    );
  }
}

/// Hasil satu sumber di pencarian global, mengikuti tampilan pilihan pengguna.
///
/// Mode grid jadi baris horizontal (jumlah kolom = jumlah sampul yang terlihat);
/// mode satu kolom jadi daftar ke bawah.
class BrowseInline extends StatelessWidget {
  const BrowseInline({super.key, required this.layout, required this.items, required this.headers});

  final BrowseLayout layout;
  final List<BrowseItem> items;
  final Map<String, String> headers;

  @override
  Widget build(BuildContext context) {
    final display = layout.display;
    if (display.isSingleColumn) {
      return Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            _singleColumnRow(context, display, items[i], headers),
            if (display == BrowseDisplay.denseList && i < items.length - 1)
              const Divider(height: 1, thickness: 1, indent: 16, endIndent: 16),
          ],
        ],
      );
    }

    const gap = 10.0, pad = 16.0;
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 3.0);
    return LayoutBuilder(builder: (context, constraints) {
      final w = layout.columns > 0
          ? (constraints.maxWidth - pad * 2 - gap * (layout.columns - 1)) / layout.columns
          : 104.0;
      final textBlock = display == BrowseDisplay.grid ? 52.0 * scale : 0.0;
      return SizedBox(
        height: w * 4 / 3 + textBlock + 8,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: pad),
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(width: gap),
          itemBuilder: (context, i) => SizedBox(
            width: w,
            child: _BrowseTile(item: items[i], headers: headers, display: display),
          ),
        ),
      );
    });
  }
}

/// Kartu bergaris + bayangan keras (gaya daftar sumber) untuk mode satu kolom.
Widget _card(BuildContext context, {required Widget child}) => NeoBox(
      margin: const EdgeInsets.fromLTRB(16, 6, 19, 8),
      color: Theme.of(context).colorScheme.surfaceContainerLowest,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(NeoBrutal.radius),
        child: Material(type: MaterialType.transparency, child: child),
      ),
    );

class _BrowseTile extends StatelessWidget {
  const _BrowseTile({required this.item, required this.headers, required this.display});

  final BrowseItem item;
  final Map<String, String> headers;
  final BrowseDisplay display;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cover = SourceCover(url: item.cover, headers: headers, heroTag: item.heroTag);

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: item.onTap,
      child: switch (display) {
        BrowseDisplay.grid => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              cover,
              const SizedBox(height: 6),
              Text(
                item.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        BrowseDisplay.compact => Stack(
            children: [
              cover,
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(6, 18, 6, 6),
                  decoration: BoxDecoration(
                    borderRadius: const BorderRadius.vertical(bottom: Radius.circular(8)),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Colors.black.withValues(alpha: 0.8)],
                    ),
                  ),
                  child: Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        _ => cover,
      },
    );
  }
}

/// Lembar pilihan tampilan jelajah: mode + jumlah kolom.
Future<void> showBrowseLayoutSheet(
  BuildContext context, {
  required NotifierProvider<BrowseLayoutNotifier, BrowseLayout> provider,
  required String title,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    builder: (_) => _BrowseLayoutSheet(provider: provider, title: title),
  );
}

class _BrowseLayoutSheet extends ConsumerWidget {
  const _BrowseLayoutSheet({required this.provider, required this.title});

  final NotifierProvider<BrowseLayoutNotifier, BrowseLayout> provider;
  final String title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final layout = ref.watch(provider);
    final notifier = ref.read(provider.notifier);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Text(title, style: theme.textTheme.titleMedium),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final d in BrowseDisplay.values)
                  ChoiceChip(
                    label: Text(d.label),
                    selected: layout.display == d,
                    onSelected: (_) => notifier.set(display: d),
                  ),
              ],
            ),
            if (!layout.display.isSingleColumn) ...[
              Text(
                layout.columns == 0 ? tr('Kolom: otomatis') : '${tr('Kolom')}: ${layout.columns}',
                style: theme.textTheme.bodyMedium,
              ),
              Slider(
                value: layout.columns.toDouble(),
                min: 0,
                max: BrowseLayoutNotifier.maxColumns.toDouble(),
                divisions: BrowseLayoutNotifier.maxColumns,
                label: layout.columns == 0 ? tr('Otomatis') : '${layout.columns}',
                onChanged: (v) => notifier.set(columns: v.round()),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
