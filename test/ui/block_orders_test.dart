import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_block/testing.dart';

import '../features/support/world.dart';

void main() {
  // Harm: a start the person did not confirm on the review, or one that answered and is not told back to its block.
  testWidgets("a block's steps run in the window's wizard, and its start answers whether it started", (tester) async {
    late BlockHost host;
    await World.startBackend(World.work);
    World.makeBlocks = (hostOf) {
      host = hostOf('one');
      return [FakeBlock(id: 'one', name: 'One')];
    };
    await World.startApp(tester);
    await World.settle(tester);
    host.go(const BlockPlace(place: 'first'));
    await World.settle(tester);
    final machine = ValueNotifier<String>('');
    addTearDown(machine.dispose);
    var starts = 0;
    bool? started;
    final shown = host.wizard(
      tester.element(find.text('page first')),
      title: 'Start work',
      steps: [
        BlockWizardStep(
          title: 'Where',
          words: 'Choose the machine.',
          panel: (_) => TextButton(
            key: const Key('choose-machine'),
            onPressed: () => machine.value = 'build-machine',
            child: const Text('build-machine'),
          ),
          check: () => machine.value.isEmpty ? 'Choose a machine before going on.' : null,
          summary: () => ['On ${machine.value}'],
        ),
        BlockWizardStep(
          title: 'How',
          panel: (_) => const Text('Unattended'),
          check: () => null,
          summary: () => ['Unattended'],
          shown: () => false,
        ),
      ],
      changes: machine,
      startLabel: () => machine.value.isEmpty ? 'Start' : 'Start on ${machine.value}',
      start: () async {
        starts++;
        return true;
      },
      canCancel: () => true,
    );
    shown.then((value) => started = value).ignore();
    await World.settle(tester);

    expect(find.text('Choose a machine before going on.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('choose-machine')));
    await World.settle(tester);
    await tester.tap(find.byKey(const Key('wizard-next')));
    await World.settle(tester);
    expect(find.text('On build-machine'), findsOneWidget);
    expect(find.text('Unattended'), findsOneWidget, reason: 'a step passed over keeps its line on the review');
    await tester.tap(find.byKey(const ValueKey<String>('wizard-step 2')));
    await World.settle(tester);
    expect(find.byKey(const Key('wizard-start')), findsOneWidget, reason: 'a step not asked cannot be gone to');
    expect(find.text('Start on build-machine'), findsOneWidget, reason: 'the start button reads its words anew');
    expect(starts, 0);
    await tester.tap(find.byKey(const Key('wizard-start')));
    await World.settle(tester);
    expect(starts, 1);
    expect(started, isTrue);
    expect(find.byKey(const Key('wizard-start')), findsNothing);
  });
}
