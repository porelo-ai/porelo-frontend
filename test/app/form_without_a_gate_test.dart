import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/start_work.dart';

import '../features/step/i_go_to_the_work.dart';
import '../features/step/i_start_new_work.dart';
import '../features/support/world.dart';
import '../support/said.dart';

/// The start form asks the machine it was opened on what it can do, and keeps to that.
void main() {
  final project = Project.from(
    said(contract.Project.fromJson, <String, dynamic>{
      'name': 'checkout',
      'file': '/srv/checkout/project.yml',
      'repositories': [
        {'name': 'checkout'},
        {'name': 'payments-api'},
      ],
    }),
  );

  FakeBackend offering(Set<String>? only) {
    final backend = FakeBackend(World.work);
    addTearDown(backend.stop);
    if (only != null) backend.offersOnly(only);
    return backend;
  }

  // Harm: the work goes to another machine with a repository it cannot take, or without the gate it has there.
  testWidgets('a form that goes on at another machine asks what that one offers', (tester) async {
    final (every, core) = (offering(null), offering({}));
    final form = StartWork();
    addTearDown(form.dispose);
    await form.open(every, project, repository: 'payments-api');
    expect((form.withoutAGate, form.repository), (false, 'payments-api'));

    form.leaveTheMachine();
    await form.openOrGoOn(core, project);
    await World.settle(tester);
    expect((form.withoutAGate, form.repository, form.needsARepository), (true, null, false));
    expect(core.askedNoGate, isNotEmpty);
    expect(core.askedNoGate, everyElement(isTrue));
    expect(core.askedBeyond, isEmpty);

    form.leaveTheMachine();
    await form.openOrGoOn(every, project);
    await World.settle(tester);
    expect((form.withoutAGate, form.needsARepository), (false, true));
    expect(every.askedNoGate, everyElement(isFalse));
  });

  // Harm: the steps change, or a start loses its gate, because the machine answered something else meanwhile.
  testWidgets('what the machine offered when the form was opened holds while it is open', (tester) async {
    final machine = offering(null);
    final form = StartWork();
    addTearDown(form.dispose);
    await form.open(machine, project, repository: 'payments-api');
    machine.offersOnly({});
    form.chooseMode(Mode.agent);
    await World.settle(tester);
    expect((form.withoutAGate, form.repository), (false, 'payments-api'));
  });

  test('its name is suggested from the project, and a repository asked for is not taken', () async {
    final form = StartWork();
    addTearDown(form.dispose);
    await form.open(offering({}), project, repository: 'payments-api');
    expect(form.repository, isNull);
    expect(form.name, startsWith('checkout'));
  });

  // Harm: the start is offered though the machine refuses it whatever else is chosen.
  testWidgets('services of the host without a gate refuse the start outright', (tester) async {
    final machine = offering({})
      ..nextReadiness = const Readiness(
        ready: false,
        outcome: StartOutcome.hostServicesNeedAGate,
        agent: '',
        provider: '',
        credential: '',
        detail: 'the project names a service of the host',
      );
    final form = StartWork();
    addTearDown(form.dispose);
    await form.open(machine, project);
    await World.settle(tester);
    expect(form.refusedOutright, isTrue);
  });

  // Harm: a person chooses Default, which needs a repository named, and the machine takes none.
  for (final (only, offered, words) in [
    (<String>{}, findsNothing, 'is not offered without a gate'),
    ({'Gate'}, findsNothing, 'is not offered without projects of its own'),
    (null, findsWidgets, 'is offered with one'),
  ]) {
    testWidgets('Default $words', (tester) async {
      await World.startBackend(World.work);
      if (only != null) World.backend.offersOnly(only);
      await World.startApp(tester);
      await iGoToTheWork(tester);
      await iStartNewWork(tester);
      await World.tapInView(tester, 'place-field start-project');
      expect(find.byKey(const ValueKey('place-choice start-project checkout')), findsOneWidget);
      expect(find.byKey(const ValueKey('place-choice start-project default')), offered);
    });
  }
}
