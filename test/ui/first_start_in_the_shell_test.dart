import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/ui/shell/start_form_view.dart';

import '../features/support/world.dart';

void main() {
  const asks = FirstStart(outcome: FirstStart.askNew, project: 'x-project', file: 'project: x-project\n', hash: 'h1');

  Future<void> toTheQuestion(WidgetTester tester, {FirstStart says = asks}) async {
    final picker = pickACheckout;
    addTearDown(() => pickACheckout = picker);
    pickACheckout = ({initialDirectory, title}) async => '/home/me/x';
    await World.startBackend(World.work);
    await World.startApp(tester);
    World.backend.theFirstStartSays = says;
    World.shell.goTo(Section.work);
    await World.settle(tester);
    await tester.tap(find.byKey(const Key('new-work')));
    await World.settle(tester);
    await World.chooseWhereItRuns(tester, project: defaultProject);
    await tester.tap(find.byKey(const Key('default-checkout')));
    await World.settle(tester);
    if (says.asks) expect(find.byKey(const Key('first-start')), findsOneWidget);
  }

  // Harm: the yes was this computer's, and the file is written on the machine selected meanwhile.
  testWidgets('a yes is given to the machine that asked, though another was selected meanwhile', (tester) async {
    await toTheQuestion(tester);
    await World.machines.add(const Machine(name: 'elsewhere', socketPath: '/unused'));
    World.machines.select(World.machines.all.firstWhere((each) => each.name == 'elsewhere'));
    await World.settle(tester);
    await tester.tap(find.byKey(const Key('first-start-yes')));
    await World.settle(tester);
    expect(World.backend.firstStartsConfirmed.single.$2, 'h1');
    expect(World.elsewhere.firstStartsConfirmed, isEmpty);
    expect(World.starting.openedOn, same(World.backend));
  });

  // Harm: the person chose Default, and the Wizard moves the work into a project of their organization by itself.
  testWidgets('a checkout of a project chosen in Default stays in Default', (tester) async {
    await toTheQuestion(
      tester,
      says: const FirstStart(outcome: FirstStart.known, project: 'checkout', notes: <String>['It did not answer.']),
    );
    expect(find.byKey(const Key('first-start')), findsNothing);
    expect(World.startStepShown(tester), 'Repositories');
    expect(World.starting.project?.name, defaultProject);
    expect(find.text('Start work in the Default project'), findsOneWidget);
    expect(find.text('It did not answer.'), findsOneWidget);
  });
}
