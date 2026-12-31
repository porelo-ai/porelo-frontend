import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/machines.dart';

import '../features/step/i_import_from_this_computer.dart';
import '../features/step/i_open_the_provider.dart';
import '../features/step/i_show_what_this_machine_can_authenticate_against.dart';
import '../features/step/i_switch_to_the_machine.dart';
import '../features/support/carrying.dart';
import '../features/support/world.dart';

const _agent = Agent(
  name: 'an-agent',
  label: 'An Agent',
  binary: 'an-agent',
  version: '',
  from: '',
  allowedDomains: <String>[],
  canLogIn: true,
);

const _subscription = <ImportableCredential>[
  ImportableCredential(agent: 'an-agent', provider: 'other-provider', kind: 'oauth'),
];

/// A host reached over ssh, chosen, with its providers shown; this computer and the host have the same agent.
Future<CarryingFakeBackend> _onAHost(WidgetTester tester) async {
  await World.startBackend(World.work);
  await World.startApp(tester);
  final host = CarryingFakeBackend(const <Task>[])
    ..nodeId = 'node-host'
    ..signsIn = true
    ..theAgentsItHas = const <Agent>[_agent]
    ..signInOf['an-agent'] = const AgentSignIn(agent: 'an-agent', state: 'NOT_SIGNED_IN');
  addTearDown(host.stop);
  World.elsewhere = host;
  for (final here in <FakeBackend>[World.here, World.backend]) {
    here
      ..signsIn = true
      ..theAgentsItHas = const <Agent>[_agent]
      ..signInOf['an-agent'] = const AgentSignIn(agent: 'an-agent', state: 'NOT_SIGNED_IN');
  }
  await World.machines.add(
    const Machine(
      name: 'elsewhere',
      socketPath: '/unused',
      host: 'runner@second.example.org',
      remoteSocket: '/run/user/1000/porelo/porelod.sock',
    ),
  );
  await World.settle(tester);
  return host;
}

Future<void> _showTheProvider(WidgetTester tester) async {
  await iSwitchToTheMachine(tester, 'elsewhere');
  await iShowWhatThisMachineCanAuthenticateAgainst(tester);
  await iOpenTheProvider(tester, 'Another Provider');
}

Future<void> _press(WidgetTester tester, String key) async {
  final button = find.byKey(Key(key));
  await tester.ensureVisible(button);
  await World.settle(tester);
  await tester.tap(button);
  await World.settle(tester);
}

/// Signs in in the dialog that is open, and says where that was asked for.
Future<void> _signsInOn(WidgetTester tester, CarryingFakeBackend host) async {
  expect(find.byKey(const Key('sign-in-dialog')), findsOneWidget);
  await _press(tester, 'sign-in-button dialog');
  expect(host.signInStarts.map((each) => (each.agent, each.remote)), <(String, bool?)>[('an-agent', true)]);
  expect(World.here.signInStarts, isEmpty);
  expect(World.backend.signInStarts, isEmpty);
}

void main() {
  // Harm: the sign-in is made on this computer, or for another agent, and the host still has none.
  testWidgets("the sign-in in a host's provider row is that agent's on that host", (tester) async {
    final host = await _onAHost(tester);
    host.theSignInsItsAgentsHold = _subscription;
    await _showTheProvider(tester);
    expect(find.byKey(const Key('import-credential an-agent')), findsNothing);
    // The machine chosen elsewhere in the window meanwhile is not the row's.
    World.machines.select(World.machines.all.firstWhere((each) => each.name != 'elsewhere'));
    await World.settle(tester);
    await _press(tester, 'provider-sign-in an-agent');
    await _signsInOn(tester, host);
  });

  // Harm: as above, or the subscription sign-in of this computer is carried instead.
  testWidgets("the sign-in offered beside this computer's credentials is that agent's on the host", (tester) async {
    final host = await _onAHost(tester);
    World.here.theSignInsItsAgentsHold = _subscription;
    await _showTheProvider(tester);
    await iImportFromThisComputer(tester, 'other-provider');
    await _press(tester, 'carry-sign-in an-agent');
    await _signsInOn(tester, host);
    expect(World.here.sealsAsked, isEmpty);
  });
}
