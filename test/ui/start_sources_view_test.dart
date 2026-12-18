import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/start_sources.dart';
import 'package:porelo_frontend/src/app/start_work.dart';
import 'package:porelo_frontend/src/ui/start_sources_view.dart';

import '../features/support/world.dart';

void main() {
  late StartWork starting;
  late StartSources sources;

  Future<void> open(WidgetTester tester, {required bool thisComputer, double width = 800, String? picks}) async {
    tester.view
      ..physicalSize = Size(width, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final machine = FakeBackend(const <Task>[]);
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
                oneRepository: const SizedBox(),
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

  testWidgets('the folder chosen is where it is made, until the machine\'s place is taken again', (tester) async {
    await open(tester, thisComputer: true, picks: '/home/me/work');
    await tester.tap(find.text('Choose folder'));
    await World.settle(tester);
    expect(starting.checkoutFolder, '/home/me/work');
    expect(find.text('Made in /home/me/work.'), findsOneWidget);
    await tester.tap(find.text('Use Porelo’s place'));
    await World.settle(tester);
    expect(starting.checkoutFolder, isNull);
  });

  // Harm: a token in an address is shown to whoever looks at the screen.
  testWidgets('no row and no line of the review shows what an address carries beside it', (tester) async {
    await open(tester, thisComputer: false);
    expect(find.textContaining('secret'), findsNothing);
    expect(find.textContaining('forge.example.org/me/api.git'), findsWidgets);
    final review = sourcesSummary(starting, sources, machine: 'saturn').join('\n');
    expect(review, isNot(contains('secret')));
    expect(review, contains('https://forge.example.org/me/api.git, the default branch, in api/'));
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
    expect(find.textContaining('a-repository-with-quite-a-long-name-2.git'), findsOneWidget);
  });

  // Harm: one branch is read on the screen and another one is sent.
  test('a branch is shown as it is sent, whatever its name looks like', () {
    expect(branchShown(const ChosenSource('api', branch: 'me@work:wip'), null), 'me@work:wip');
  });
}
