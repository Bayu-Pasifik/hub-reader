import 'package:material_ui/material_ui.dart';

import '../../core/i18n/strings.dart';
import '../haptics.dart';

/// Geser baris bab ke kanan untuk menandai sudah/belum dibaca. Barisnya tidak
/// pernah dihapus: [onToggleRead] dijalankan lalu baris kembali ke tempatnya.
class SwipeChapter extends StatelessWidget {
  const SwipeChapter({
    super.key,
    required this.id,
    required this.done,
    required this.onToggleRead,
    required this.child,
    this.enabled = true,
  });

  /// Kunci unik baris (mis. URL bab).
  final String id;

  /// Bab sudah dibaca sekarang (geser = tandai belum dibaca).
  final bool done;
  final VoidCallback onToggleRead;
  final Widget child;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    final scheme = Theme.of(context).colorScheme;
    return Dismissible(
      key: ValueKey('swipe-$id'),
      direction: DismissDirection.startToEnd,
      dismissThresholds: const {DismissDirection.startToEnd: 0.3},
      confirmDismiss: (_) async {
        Haptics.tick();
        onToggleRead();
        return false;
      },
      background: Container(
        color: scheme.secondaryContainer,
        alignment: AlignmentDirectional.centerStart,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(done ? Icons.remove_done : Icons.done_all, color: scheme.onSecondaryContainer),
            const SizedBox(width: 8),
            Text(
              done ? tr('Belum dibaca') : tr('Sudah dibaca'),
              style: TextStyle(color: scheme.onSecondaryContainer, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
      child: child,
    );
  }
}
