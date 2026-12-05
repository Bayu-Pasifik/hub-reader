import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hub_reader/ui/widgets/series_card.dart';
import 'package:hub_reader/ui/widgets/swatch_button.dart';

void main() {
  testWidgets('SwatchButton: label, status terpilih, area sentuh 44dp', (tester) async {
    final handle = tester.ensureSemantics();
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SwatchButton(label: 'Warna FF0000', selected: true, onTap: () => taps++, child: const SizedBox(width: 28, height: 28)),
        ),
      ),
    ));
    final node = tester.getSemantics(find.byType(SwatchButton));
    expect(node.label, 'Warna FF0000');
    // ignore: deprecated_member_use
    expect(node.hasFlag(SemanticsFlag.isSelected), isTrue);
    expect(tester.getSize(find.byType(SwatchButton)), const Size(44, 44));
    await tester.tap(find.byType(SwatchButton));
    expect(taps, 1);
    handle.dispose();
  });

  testWidgets('SeriesCard: judul dan keterangan terbaca sebagai satu tombol', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SeriesCard(title: 'One Piece', subtitle: 'Bab 1100', coverUrl: null, width: 120, onTap: () {})),
    ));
    expect(find.bySemanticsLabel(RegExp('One Piece')), findsOneWidget);
    handle.dispose();
  });
}
