import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_block/testing.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/ui/shell_rail.dart';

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
    expect(find.byKey(const Key('wizard-change-0')), findsOneWidget);
    expect(find.byKey(const Key('wizard-change-1')), findsNothing);
    expect(find.text('Start on build-machine'), findsOneWidget, reason: 'the start button reads its words anew');
    expect(starts, 0);
    await tester.tap(find.byKey(const Key('wizard-start')));
    await World.settle(tester);
    expect(starts, 1);
    expect(started, isTrue);
    expect(find.byKey(const Key('wizard-start')), findsNothing);
  });

  // Harm: several hundred that wait read as 99, or as Needs you's own count.
  testWidgets('a count beside Needs you shows its whole number, apart from that of Needs you', (tester) async {
    tester.view
      ..physicalSize = const Size(1280, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ShellRail(
            section: Section.work,
            badges: const [
              (
                'b',
                BlockBadge(
                  count: 343,
                  words: '343 wait',
                  place: BlockPlace(place: 'review'),
                ),
              ),
            ],
            running: 0,
            work: 0,
            needing: 2,
            machines: 0,
            projects: 0,
            width: 280,
            onGo: (_) {},
            onRefresh: () {},
            onStopEverywhere: null,
          ),
        ),
      ),
    );
    await tester.pump();
    final count = find.byKey(const Key('rail-badge b review'));
    expect(find.descendant(of: find.byKey(const ValueKey('rail attention')), matching: count), findsOneWidget);
    expect(find.descendant(of: count, matching: find.text('343')), findsOneWidget);
    final own = tester.widget<Badge>(find.byKey(const Key('needing-count-badge')));
    expect((own.label! as Text).data, '2');
  });
}
