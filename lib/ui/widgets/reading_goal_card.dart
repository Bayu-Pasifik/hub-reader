import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/strings.dart';
import '../../state/reading_stats_provider.dart';

/// Kartu target membaca harian: bilah kemajuan hari ini dan tombol ubah target.
class ReadingGoalCard extends ConsumerWidget {
  const ReadingGoalCard({super.key, required this.secondsToday});

  final int secondsToday;

  Future<void> _pick(BuildContext context, WidgetRef ref, int current) async {
    final picked = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(tr('Target membaca harian')),
        children: [
          RadioGroup<int>(
            groupValue: current,
            onChanged: (v) => Navigator.pop(context, v),
            child: Column(children: [
              for (final m in ReadingGoalNotifier.presets)
                RadioListTile<int>(value: m, title: Text(trp('{n} menit per hari', {'n': m}))),
            ]),
          ),
          if (current != 0)
            TextButton(onPressed: () => Navigator.pop(context, 0), child: Text(tr('Matikan target'))),
        ],
      ),
    );
    if (picked != null) await ref.read(readingGoalProvider.notifier).set(picked);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goal = ref.watch(readingGoalProvider);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final fraction = ReadingGoalNotifier.fraction(goalMinutes: goal, secondsToday: secondsToday);
    final minutes = secondsToday ~/ 60;

    if (goal == 0) {
      return Card.outlined(
        margin: EdgeInsets.zero,
        child: ListTile(
          leading: const Icon(Icons.flag_outlined),
          title: Text(tr('Atur target membaca harian')),
          subtitle: Text(tr('Bantu menjaga kebiasaan membaca.')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _pick(context, ref, goal),
        ),
      );
    }
    final done = fraction >= 1;
    return Card.filled(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(done ? Icons.emoji_events_outlined : Icons.flag_outlined, size: 18, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  done ? tr('Target hari ini tercapai') : tr('Target hari ini'),
                  style: text.titleSmall,
                ),
              ),
              IconButton(
                tooltip: tr('Ubah target'),
                icon: const Icon(Icons.edit_outlined, size: 20),
                onPressed: () => _pick(context, ref, goal),
              ),
            ]),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Semantics(
                label: trp('{a} dari {b} menit', {'a': minutes, 'b': goal}),
                child: LinearProgressIndicator(value: fraction, minHeight: 10),
              ),
            ),
            const SizedBox(height: 6),
            Text(trp('{a} / {b} menit', {'a': minutes, 'b': goal}), style: text.bodySmall),
          ],
        ),
      ),
    );
  }
}
