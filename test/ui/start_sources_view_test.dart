import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/start_sources.dart';
import 'package:porelo_frontend/src/app/start_work.dart';
import 'package:porelo_frontend/src/ui/start_parts.dart';
import 'package:porelo_frontend/src/ui/start_sources_view.dart';

import '../features/support/world.dart';

void main() {
  late StartWork starting;
  late StartSources sources;
  late FakeBackend machine;

  Future<void> open(WidgetTester tester, {required bool thisComputer, double width = 800, String? picks}) async {
    tester.view
      ..physicalSize = Size(width, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    machine = FakeBackend(const <Task>[]);
    starting = StartWork();
    sources = StartSources(machine);
    addTearDown(starting.dispose);
    addTearDown(sources.dispose);
    await starting.open(machine, machine.theProjectsItHas.first);
    await starting.chooseWay(StartWay.myForges);
    starting.putIn(const ChosenSource('https://me:secret@forge.example.org/me/api.git'));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ListenableBuilder(
              listenable: starting,
              builder: (_, _) => StartSourcesPanel(
                starting: starting,
                sources: sources,
                machine: 'saturn',
                thisComputer: thisComputer,
                pickAFolder: ({initialDirectory, title}) async => picks,
              ),
            ),
          ),
        ),
      ),
    );
    await World.settle(tester);
  }

  // Harm: a folder of this computer is named to another machine, which makes the checkout somewhere else or nowhere.
  testWidgets('a folder is chosen only on this computer, elsewhere the machine\'s place is named', (tester) async {
    await open(tester, thisComputer: false);
    expect(find.text('Choose folder'), findsNothing);
    expect(find.textContaining('saturn’s own place for checkouts'), findsOneWidget);
  });

  testWidgets('the folder chosen is where it is made', (tester) async {
    await open(tester, thisComputer: true, picks: '/home/me/work');
    await tester.tap(find.text('Choose folder'));
    await World.settle(tester);
    expect(starting.checkoutFolder, '/home/me/work');
    expect(find.text('/home/me/work'), findsOneWidget);
  });

  // Harm: a branch nobody could read passes as known, or a forge that does not answer once keeps the work from starting.
  testWidgets('a default branch that could not be read is said, holds nothing and is read again', (tester) async {
    const address = 'https://forge.example.org/me/web.git';
    await open(tester, thisComputer: false);
    final served = machine.sources;
    served.failing['RepositoryBranches'] = const VarlinkException('org.fuin.porelo.Tasks1.Failed', {
      'message': 'the forge did not answer.',
    });
    starting.putIn(const ChosenSource(address));
    await World.settle(tester);
    expect(find.text('Not read'), findsWidgets);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey<String>('start-source-branch-said $address'))).data,
      contains('could not be read: the forge did not answer. '),
    );
    expect(starting.repositoryProblem, isNull);
    served.failing.clear();
    served.defaults[address] = 'trunk';
    await tester.tap(find.byKey(const ValueKey<String>('start-source-branch $address')));
    await World.settle(tester);
    expect(find.byKey(const ValueKey<String>('start-source-branch-said $address')), findsNothing);
    expect(find.text('trunk'), findsWidgets);
  });

  // Harm: a token in an address is shown to whoever looks at the screen.
  testWidgets('no row shows what an address carries beside it', (tester) async {
    await open(tester, thisComputer: false);
    expect(find.textContaining('secret'), findsNothing);
    expect(find.textContaining('forge.example.org/me/api.git'), findsWidgets);
  });

  testWidgets('the step fits a narrow window with several long names', (tester) async {
    await open(tester, thisComputer: true, width: 390);
    for (var at = 0; at < 3; at++) {
      starting.putIn(
        ChosenSource(
          'https://forge.example.org/an-organization-with-a-long-name/a-repository-with-quite-a-long-name-$at.git',
          branch: 'feature/a-branch-whose-name-does-not-fit-on-a-narrow-window-either',
        ),
      );
    }
    await World.settle(tester);
    expect(tester.takeException(), isNull);
    final last = find.textContaining('a-repository-with-quite-a-long-name-2.git');
    await tester.scrollUntilVisible(
      last,
      100,
      scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first,
    );
    expect(last, findsOneWidget);
  });

  // Harm: on a narrow window the list of machines or branches opens beside the screen, where nothing can be chosen.
  testWidgets('a list opens whole on a narrow window, wherever its field stands', (tester) async {
    tester.view
      ..physicalSize = const Size(390, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final at in const <double>[0, 150, 300]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: EdgeInsets.only(left: at, top: 100),
              child: DropDown(
                key: ValueKey<double>(at),
                field: (_, toggle, {required open}) => TextButton(onPressed: toggle, child: const Text('open')),
                list: (_, _) => const SizedBox(key: Key('list'), height: 100),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      final list = tester.getRect(find.byKey(const Key('list')));
      expect(list.left, greaterThanOrEqualTo(0));
      expect(list.right, lessThanOrEqualTo(390));
    }
  });

  // Harm: one branch is read on the screen and another one is sent.
  test('a branch is shown as it is sent, whatever its name looks like', () {
    expect(branchShown(const ChosenSource('api', branch: 'me@work:wip'), null), 'me@work:wip');
  });
}
