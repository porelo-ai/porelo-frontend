import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/ui/expandable_list_row.dart';
import 'package:porelo_frontend/src/ui/filtered_list_section.dart';

final _head = find.byKey(const ValueKey<String>('group-fold Providers'));

Future<TextEditingController> _show(WidgetTester tester, {double width = 1280, GroupOpener? opensIt}) async {
  final opener = opensIt ?? GroupOpener();
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = Size(width, 800);
  addTearDown(tester.view.reset);
  final filter = TextEditingController();
  addTearDown(filter.dispose);
  addTearDown(opener.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ListenableBuilder(
          listenable: filter,
          builder: (context, _) => FoldedRowsCard(
            key: const Key('group'),
            title: 'Providers',
            count: '2',
            filter: filter,
            opener: opener,
            marks: const [StateChip('1 not authenticated', toneWords: 'waiting')],
            empty: const Text('Nothing matches.'),
            children: [
              for (final name in ['anthropic', 'openrouter'])
                if (passesFilter(filter, name)) Text(name),
            ],
          ),
        ),
      ),
    ),
  );
  return filter;
}

void main() {
  for (final width in const [1280.0, 390.0]) {
    testWidgets('a group is folded at first, with its number and what needs the person, at ${width.toInt()}', (
      tester,
    ) async {
      await _show(tester, width: width);
      expect(find.text('Providers'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text('anthropic'), findsNothing);
      expect(find.text('1 not authenticated'), findsOneWidget);

      await tester.tap(_head);
      await tester.pumpAndSettle();
      expect(find.text('anthropic'), findsOneWidget);
      expect(find.text('1 not authenticated'), findsNothing);

      await tester.tap(_head);
      await tester.pumpAndSettle();
      expect(find.text('anthropic'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  // Harm: a filter's hit stays behind a folded head, and the person takes it for missing.
  testWidgets('a filter opens a group with hits, and leaves it as it stood once cleared', (tester) async {
    final filter = await _show(tester);
    filter.text = 'open';
    await tester.pumpAndSettle();
    expect(find.text('openrouter'), findsOneWidget);
    filter.text = 'no such one';
    await tester.pumpAndSettle();
    expect(find.text('Nothing matches.'), findsNothing);
    filter.clear();
    await tester.pumpAndSettle();
    expect(find.text('openrouter'), findsNothing);

    await tester.tap(_head);
    filter.text = 'open';
    await tester.pumpAndSettle();
    filter.clear();
    await tester.pumpAndSettle();
    expect(find.text('anthropic'), findsOneWidget);
  });

  // Harm: a link leads to a folded head, and what it was for is not to be seen.
  testWidgets('what leads to one of its rows opens the group', (tester) async {
    final opener = GroupOpener();
    await _show(tester, opensIt: opener);
    expect(find.text('anthropic'), findsNothing);
    opener.open();
    await tester.pumpAndSettle();
    expect(find.text('anthropic'), findsOneWidget);
  });

  // Harm: the link comes before the machine has answered, and the group stands folded once it has.
  testWidgets('a group asked for before it stands is open when it does, and that once', (tester) async {
    final opener = GroupOpener()..open();
    await _show(tester, opensIt: opener);
    await tester.pumpAndSettle();
    expect(find.text('anthropic'), findsOneWidget);
    await tester.tap(_head);
    await tester.pumpAndSettle();
    expect(find.text('anthropic'), findsNothing);
  });
}
