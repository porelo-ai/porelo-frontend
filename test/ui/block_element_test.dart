import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_block/testing.dart';
import 'package:porelo_frontend/src/app/window_blocks.dart';
import 'package:porelo_frontend/src/ui/block_element.dart';

class _Throws extends StatelessWidget {
  const _Throws(this.when);

  final bool Function() when;

  @override
  Widget build(BuildContext context) => when() ? throw StateError('below') : const Text('recovered');
}

void main() {
  final logged = <String>[];
  late FakeBlock block;
  late WindowBlocks blocks;

  setUp(() {
    logged.clear();
    block = FakeBlock(id: 'one', name: 'One');
    blocks = WindowBlocks([block], log: logged.add);
  });

  Future<void> show(WidgetTester tester, WidgetBuilder builder) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              BlockElement(blocks: blocks, block: block, what: 'page', builder: builder),
              const Text('beside'),
            ],
          ),
        ),
      ),
    );
  }

  testWidgets('a throwing builder shows one line, leaves its neighbor and is built anew on Again', (tester) async {
    var broken = true;
    await show(tester, (_) => broken ? throw StateError('own') : const Text('recovered'));
    expect(find.text('One could not show this.'), findsOneWidget);
    expect(find.text('beside'), findsOneWidget);
    expect(logged.single, allOf(contains('one'), contains('page'), contains('own')));
    broken = false;
    await tester.tap(find.byKey(const Key('block-again')));
    await tester.pump();
    expect(find.text('recovered'), findsOneWidget);
    expect(find.byKey(const Key('block-failed')), findsNothing);
  });

  testWidgets('an error below the builder is contained the same way', (tester) async {
    var broken = true;
    final before = ErrorWidget.builder;
    try {
      containBlockErrors();
      await show(tester, (_) => _Throws(() => broken));
      expect(tester.takeException(), isA<StateError>());
      expect(find.text('One could not show this.'), findsOneWidget);
      expect(find.text('beside'), findsOneWidget);
      expect(logged.single, contains('below'));
      broken = false;
      await tester.tap(find.byKey(const Key('block-again')));
      await tester.pump();
      expect(find.text('recovered'), findsOneWidget);
    } finally {
      ErrorWidget.builder = before;
    }
  });

  testWidgets('an error outside a block is drawn as before', (tester) async {
    final before = ErrorWidget.builder;
    try {
      ErrorWidget.builder = blockErrorWidget((details) => const Text('as before', textDirection: TextDirection.ltr));
      await tester.pumpWidget(_Throws(() => true));
      expect(tester.takeException(), isA<StateError>());
      expect(find.text('as before'), findsOneWidget);
    } finally {
      ErrorWidget.builder = before;
    }
  });
}
