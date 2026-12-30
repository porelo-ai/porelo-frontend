import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/add_machine.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/ui/add_machine_wizard.dart';

import '../support/install_stand_in.dart';
import '../support/machine_look_stand_in.dart';
import '../support/real_letters.dart';

/// The step *The machine* of *Add a machine*.
void main() {
  setUpAll(loadRealLetters);

  Future<({AddMachine adding, Future<Machine?> added})> open(WidgetTester tester, MachineStandIn there) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final adding = AddMachine()
      ..address = '203.0.113.10'
      ..login = 'rowan';
    addTearDown(adding.dispose);
    late Future<Machine?> added;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => added = showDialog<Machine>(
              context: context,
              builder: (_) => AddMachineWizard(
                adding: adding,
                onMachine: InstallStandIn().onMachine,
                inTheVm: InstallStandIn().inTheVm,
                desk: LinuxDesk(const {'USER': 'rowan'}),
                looking: ({required login, destination}) => there.look(login: login, destination: destination),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('wizard-next')));
    await tester.pumpAndSettle();
    return (adding: adding, added: added);
  }

  bool canGoOn(WidgetTester tester) =>
      tester.widget<FilledButton>(find.byKey(const Key('wizard-next'))).onPressed != null;

  // Harm: a person who goes on to a machine whose key nobody compared.
  testWidgets('a machine with an unknown key is looked at only once its key was compared', (tester) async {
    final there = MachineStandIn(known: false);
    final opened = await open(tester, there);
    expect(canGoOn(tester), isFalse);
    expect(find.byKey(const Key('found-machine')), findsNothing);
    expect(there.ran, isEmpty);

    await tester.tap(find.byKey(const Key('host-key-compared')));
    await tester.pumpAndSettle();
    expect(find.text('Debian GNU/Linux 13, 4 processors, 16 GB of memory, 120 GB free'), findsOneWidget);
    expect(find.text('The login may use sudo'), findsOneWidget);
    expect(canGoOn(tester), isTrue);
    expect(opened.adding.system?.id, 'debian');
  });

  // Harm: a key ticked by a slip stays trusted, and whoever answers with it is logged into from then on.
  testWidgets('a key ticked by a slip is taken out again by its tick, by Back and by Cancel', (tester) async {
    final there = MachineStandIn(known: false);
    await open(tester, there);
    Future<void> press(String key) async {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    await press('host-key-compared');
    await press('host-key-compared');
    expect((there.accepted.length, there.dropped.length), (1, 1));
    expect(canGoOn(tester), isFalse);
    await press('host-key-compared');
    await press('wizard-back');
    expect(there.dropped, hasLength(2));
    await press('wizard-next');
    expect(canGoOn(tester), isFalse, reason: 'it is compared once more');
    await press('host-key-compared');
    await press('wizard-leave');
    expect((there.accepted.length, there.dropped.length), (3, 3));
  });

  // Harm: a machine the person has known for long is a stranger after they looked at it once here.
  testWidgets('a key known before stays known, and one of a machine that is added too', (tester) async {
    final known = MachineStandIn();
    await open(tester, known);
    await tester.tap(find.byKey(const Key('wizard-leave')));
    await tester.pumpAndSettle();
    expect(known.dropped, isEmpty);
    final added = MachineStandIn(
      known: false,
      printed: MachineStandIn.answer(accounts: '[{"name":"rowan","vault":true}]'),
    );
    await open(tester, added);
    await tester.tap(find.byKey(const Key('host-key-compared')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('wizard-add')));
    await tester.pumpAndSettle();
    expect(added.dropped, isEmpty);
  });

  // Harm: an address somebody else answers at, shown like a machine never seen before.
  testWidgets('a key that is not the one known is said in so many words', (tester) async {
    await open(tester, MachineStandIn(known: false, changed: true));
    expect(find.byKey(const Key('host-key-changed')), findsOneWidget);
  });

  // Harm: Porelo installed again where it runs.
  testWidgets('a machine Porelo runs on is only added, by its name and as this login', (tester) async {
    final there = MachineStandIn(printed: MachineStandIn.answer(accounts: '[{"name":"rowan","vault":true}]'));
    final opened = await open(tester, there);
    expect(opened.adding.steps, [AddStep.where, AddStep.machine]);
    expect(find.byKey(const Key('wizard-next')), findsNothing);
    await tester.enterText(find.byKey(const Key('machine-name')), 'build');
    await tester.pump();
    await tester.tap(find.byKey(const Key('wizard-add')));
    await tester.pumpAndSettle();
    final machine = await opened.added;
    expect(
      (machine?.name, machine?.host, machine?.remoteSocket),
      ('build', 'rowan@203.0.113.10', '/run/user/1000/porelo/porelod.sock'),
    );
    expect(there.ran, hasLength(2), reason: 'only looked at');
  });

  // Harm: what was found on one machine taken for another.
  testWidgets('another login is looked at anew', (tester) async {
    final there = MachineStandIn();
    await open(tester, there);
    await tester.tap(find.byKey(const Key('wizard-back')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('machine-login')), 'ubuntu');
    await tester.pump();
    await tester.tap(find.byKey(const Key('wizard-next')));
    await tester.pumpAndSettle();
    expect(there.checked, ['rowan@203.0.113.10', 'ubuntu@203.0.113.10']);
  });

  testWidgets('a machine that cannot be looked at says why, and can be asked again', (tester) async {
    final there = MachineStandIn()..refused = 'Connection refused';
    await open(tester, there);
    expect(find.textContaining('does not answer'), findsOneWidget);
    there.refused = null;
    await tester.tap(find.byKey(const Key('setup-look-again')));
    await tester.pumpAndSettle();
    expect(canGoOn(tester), isTrue);
  });
}
