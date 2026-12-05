import 'package:flutter_test/flutter_test.dart';
import 'package:hub_reader/ui/widgets/swipe_chapter.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('geser ke kanan memanggil onToggleRead dan baris tetap ada', (tester) async {
    var toggles = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SwipeChapter(
          id: 'c1',
          done: false,
          onToggleRead: () => toggles++,
          child: const ListTile(title: Text('Bab 1')),
        ),
      ),
    ));
    await tester.drag(find.text('Bab 1'), const Offset(400, 0));
    await tester.pumpAndSettle();
    expect(toggles, 1);
    expect(find.text('Bab 1'), findsOneWidget);
  });

  testWidgets('geser ke kiri tidak melakukan apa-apa dan enabled=false melewatkan pembungkus', (tester) async {
    var toggles = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(children: [
          SwipeChapter(id: 'a', done: true, onToggleRead: () => toggles++, child: const ListTile(title: Text('A'))),
          SwipeChapter(id: 'b', done: true, enabled: false, onToggleRead: () => toggles++, child: const ListTile(title: Text('B'))),
        ]),
      ),
    ));
    await tester.drag(find.text('A'), const Offset(-400, 0));
    await tester.pumpAndSettle();
    expect(toggles, 0);
    expect(find.byType(Dismissible), findsOneWidget);
  });
}
