import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/add_machine.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/ui/add_machine_wizard.dart';

import '../features/support/world.dart' show World;
import '../support/install_stand_in.dart';
import '../support/machine_look_stand_in.dart';
import '../support/real_letters.dart';

/// A setup that was left, and the window closed: it goes on where it stood.
void main() {
  setUpAll(loadRealLetters);

  Map<String, Object?>? kept;
  setUp(() => kept = null);

  Future<InstallStandIn> open(WidgetTester tester, {MachineStandIn? machine, InstallStandIn? install}) async {
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final standIn = install ?? InstallStandIn();
    final there = machine ?? MachineStandIn();
    final adding = AddMachine();
    addTearDown(adding.dispose);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDialog<Machine>(
              context: context,
              builder: (_) => AddMachineWizard(
                adding: adding,
                desk: LinuxDesk(const {}),
                onMachine: standIn.onMachine,
                inTheVm: standIn.inTheVm,
                looking: ({required login, destination}) => there.look(login: login, destination: destination),
                left: kept,
                keep: (answers) async => kept = answers,
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await World.settle(tester);
    return standIn;
  }

  Future<void> press(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(Key(key)));
    await tester.pump();
    await tester.tap(find.byKey(Key(key)));
    await World.settle(tester);
  }

  Future<void> name(WidgetTester tester) async {
    await tester.enterText(find.byKey(const Key('machine-address')), '203.0.113.10');
    await tester.enterText(find.byKey(const Key('machine-login')), 'rowan');
    await World.settle(tester);
  }

  testWidgets('nothing is offered where nothing was left', (tester) async {
    await open(tester);
    expect(find.byKey(const Key('setup-left')), findsNothing);
    await press(tester, 'wizard-leave');
    expect(kept, isNull, reason: 'nothing was answered yet');
  });

  // Harm: everything is asked again, or the answers of before are taken without looking at the machine.
  testWidgets('left at what it gets, it looks at the machine again and goes on there', (tester) async {
    await open(tester);
    await name(tester);
    await press(tester, 'wizard-next');
    await press(tester, 'wizard-next');
    await press(tester, 'machine-use workedOn');
    await press(tester, 'wizard-next');
    await press(tester, 'setup-agent porelo-agent-pi');
    await press(tester, 'wizard-leave');

    final machine = MachineStandIn();
    await open(tester, machine: machine);
    expect(find.text('The setup of Porelo was left'), findsOneWidget);
    expect(machine.ran, isEmpty);
    await press(tester, 'setup-go-on');
    expect(machine.ran, isNotEmpty);
    final agent = tester.widget<CheckboxListTile>(find.byKey(const Key('setup-agent porelo-agent-pi')));
    expect(agent.value, isTrue);
  });

  // Harm: the machine cannot be used any more, and the wizard goes on as if it could.
  testWidgets('a machine that cannot be used now holds it at the machine', (tester) async {
    await open(tester);
    await name(tester);
    for (var i = 0; i < 3; i++) {
      await press(tester, 'wizard-next');
    }
    await press(tester, 'wizard-leave');
    await open(tester, machine: MachineStandIn(printed: MachineStandIn.answer(systemd: false)));
    await press(tester, 'setup-go-on');
    expect(find.byKey(const Key('setup-look-again')), findsOneWidget);
    expect(find.byKey(const Key('setup-agent porelo-agent-pi')), findsNothing);
  });

  // Harm: a second setup starts beside the one that still runs there; or the password of sudo lies in the settings.
  testWidgets('left while it installs, it follows the same run and starts none', (tester) async {
    final machine = MachineStandIn(sudo: (1, 'sudo: a password is required'));
    final first = InstallStandIn();
    first.setup.prints(['== Porelo =='], null);
    await open(tester, machine: machine, install: first);
    await name(tester);
    await press(tester, 'wizard-next');
    await press(tester, 'wizard-next');
    await press(tester, 'machine-use workedOn');
    await press(tester, 'wizard-next');
    await press(tester, 'setup-agent porelo-agent-pi');
    await press(tester, 'wizard-next');
    await tester.enterText(find.byKey(const Key('sudo-password')), 'a password of a test');
    await World.settle(tester);
    await press(tester, 'wizard-install');
    expect(first.setup.started, hasLength(1));
    expect('$kept', isNot(contains('a password of a test')));
    expect(kept!['run'], first.setup.started.single);

    final second = InstallStandIn();
    second.setup.prints(['== Porelo =='], null);
    await open(tester, machine: machine, install: second);
    await press(tester, 'setup-go-on');
    // sudo asks for the password again, which nobody kept.
    await tester.enterText(find.byKey(const Key('sudo-password')), 'a password of a test');
    await World.settle(tester);
    await press(tester, 'wizard-install');
    expect(second.setup.started, isEmpty);
    expect(second.setup.followedFrom, [0]);
  });

  testWidgets('without a password to ask for, it follows the run at once', (tester) async {
    final first = InstallStandIn();
    first.setup.prints(['== Porelo =='], null);
    await open(tester, install: first);
    await name(tester);
    await press(tester, 'wizard-next');
    await press(tester, 'wizard-next');
    await press(tester, 'machine-use workedOn');
    await press(tester, 'wizard-next');
    await press(tester, 'setup-agent porelo-agent-pi');
    await press(tester, 'wizard-next');
    await press(tester, 'wizard-install');

    final second = InstallStandIn();
    second.setup.prints(['== Porelo =='], null);
    // What the run did so far is found there, and is its own.
    final machine = MachineStandIn(
      printed: MachineStandIn.answer(porelo: true, accounts: '[{"name":"rowan","vault":false}]'),
    );
    await open(tester, machine: machine, install: second);
    await press(tester, 'setup-go-on');
    expect(second.setup.started, isEmpty);
    expect(second.setup.followedFrom, [0]);
  });

  test('a run is gone on with for the very machine and options it was started for alone', () async {
    final adding = AddMachine();
    addTearDown(adding.dispose);
    await adding.startsRun('r-1', forWhat: 'rowan@203.0.113.10 --agents porelo-agent-pi');
    final again = AddMachine()..takeKept(adding.kept);
    addTearDown(again.dispose);
    expect(again.runLeftFor('rowan@203.0.113.10 --agents porelo-agent-pi'), 'r-1');
    expect(again.runLeftFor('rowan@203.0.113.11 --agents porelo-agent-pi'), isNull);
  });

  // Harm: a setup nobody wants to go on with stands on the first page for good.
  testWidgets('a setup that was left can be discarded, and is not offered again', (tester) async {
    await open(tester);
    await name(tester);
    await press(tester, 'wizard-next');
    await press(tester, 'wizard-leave');
    expect(kept, isNotNull);
    await open(tester);
    await press(tester, 'setup-discard');
    expect(find.byKey(const Key('setup-left')), findsNothing);
    await press(tester, 'wizard-leave');
    await open(tester);
    expect(find.byKey(const Key('setup-left')), findsNothing);
  });

  // Harm: the parts of a machine are installed a second time beside the run that goes on there.
  test('the run of the parts is kept until it ended, for the very parts it was started for', () async {
    final adding = AddMachine();
    addTearDown(adding.dispose);
    await adding.keepsPartsRun('p-1', forWhat: 'forge');
    final again = AddMachine()..takeKept(adding.kept);
    addTearDown(again.dispose);
    expect(again.partsRunLeftFor('forge'), 'p-1');
    expect(again.partsRunLeftFor('matrix'), isNull);
    await again.keepsPartsRun(null, forWhat: 'forge');
    expect((AddMachine()..takeKept(again.kept)).partsRunLeftFor('forge'), isNull);
  });
}
