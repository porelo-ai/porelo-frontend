import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/add_machine.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/ui/add_machine_wizard.dart';

import '../support/install_stand_in.dart';
import '../support/machine_look_stand_in.dart';
import '../support/real_letters.dart';

void main() {
  // Whether every step's name has room depends on how wide words are.
  setUpAll(loadRealLetters);

  Future<AddMachine> open(
    WidgetTester tester,
    Desk desk, {
    MachinePlace place = MachinePlace.overSsh,
    List<String> setAside = const [],
  }) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final adding = AddMachine(place: place, setAside: setAside);
    addTearDown(adding.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AddMachineWizard(
            adding: adding,
            onMachine: InstallStandIn().onMachine,
            inTheVm: InstallStandIn().inTheVm,
            desk: desk,
            looking: ({required login, destination}) => MachineStandIn().look(login: login, destination: destination),
          ),
        ),
      ),
    );
    return adding;
  }

  Finder place(MachinePlace which) => find.byKey(Key('machine-place ${which.name}'));
  const next = Key('wizard-next');
  bool canGoOn(WidgetTester tester) => tester.widget<FilledButton>(find.byKey(next)).onPressed != null;

  for (final (desk, name, here) in <(Desk, String, MachinePlace)>[
    (MacDesk(const {}), 'This Mac', MachinePlace.here),
    (WindowsDesk(const {}), 'This computer', MachinePlace.here),
    (LinuxDesk(const {}), 'This computer', MachinePlace.thisLinux),
  ]) {
    // Harm: somebody on Linux led into making a VM, or on a Mac told that Porelo goes onto the Mac itself.
    testWidgets('the first page names this computer on ${desk.runtimeType}', (tester) async {
      final adding = await open(tester, desk);
      expect(find.descendant(of: place(here), matching: find.text(name)), findsOneWidget);
      await tester.tap(place(here));
      await tester.pump();
      expect(adding.place, here);
      expect(find.byKey(const Key('machine-address')), findsNothing, reason: 'nothing is reached over SSH');
      for (final step in adding.steps) {
        expect(find.text(step.title), findsOneWidget, reason: '${step.title} at the top');
      }
      expect(adding.steps[1], here == MachinePlace.here ? AddStep.vm : AddStep.machine);
      expect(canGoOn(tester), isTrue);
    });
  }

  // Harm: a person who goes on without having said which machine, or loses what they typed by going back.
  testWidgets('a machine over SSH is gone on with once its address and login stand, and they stay on the way back', (
    tester,
  ) async {
    final adding = await open(tester, LinuxDesk(const {}));
    expect(canGoOn(tester), isFalse);
    expect(find.text("Give the machine's address."), findsOneWidget);
    await tester.enterText(find.byKey(const Key('machine-address')), '203.0.113.10');
    await tester.pump();
    expect(find.text('Give your login there.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('machine-login')), 'ubuntu');
    await tester.pump();
    await tester.tap(find.byKey(next));
    await tester.pump();
    expect(find.byKey(const Key('machine-address')), findsNothing, reason: 'the next step');
    await tester.tap(find.byKey(const ValueKey('wizard-step 1')));
    await tester.pump();
    expect(find.text('203.0.113.10'), findsOneWidget);
    expect(find.text('ubuntu'), findsOneWidget);
    expect((adding.address, adding.login), ('203.0.113.10', 'ubuntu'));
  });

  testWidgets('a machine another program connects stands under the other ways', (tester) async {
    final adding = await open(tester, LinuxDesk(const {}));
    expect(place(MachinePlace.forwarded), findsNothing, reason: 'folded');
    await tester.tap(find.byKey(const Key('machine-other-ways')));
    await tester.pump();
    await tester.ensureVisible(place(MachinePlace.forwarded));
    await tester.tap(place(MachinePlace.forwarded));
    await tester.pump();
    expect(canGoOn(tester), isFalse);
    await tester.enterText(find.byKey(const Key('machine-socket')), '/tmp/porelod-remote.sock');
    await tester.pump();
    expect(canGoOn(tester), isTrue);
    expect(adding.steps, [AddStep.where, AddStep.machine]);
  });

  // Harm: a machine is added under the name of a saved host that cannot be read.
  testWidgets('the name of a saved machine that cannot be read keeps the button gray and says why', (tester) async {
    final adding = await open(tester, LinuxDesk(const {}), place: MachinePlace.forwarded, setAside: ['build']);
    adding.socket = '/tmp/porelod-remote.sock';
    await tester.pump();
    await tester.tap(find.byKey(next));
    await tester.pump();
    bool canAdd() => tester.widget<FilledButton>(find.byKey(const Key('wizard-add'))).onPressed != null;
    expect(canAdd(), isTrue, reason: 'the name proposed is free');
    await tester.enterText(find.byKey(const Key('machine-name')), 'build');
    await tester.pump();
    expect(find.text('A saved machine called build cannot be read. Choose another name.'), findsOneWidget);
    expect(canAdd(), isFalse);
  });

  // Harm: ssh is asked about a machine that is only a socket here, or the socket's own connection is taken over.
  testWidgets('a forwarded socket is added by its name, and nothing is looked at', (tester) async {
    final there = MachineStandIn();
    final adding = AddMachine(place: MachinePlace.forwarded)..socket = '/tmp/porelod-remote.sock';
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
                desk: LinuxDesk(const {}),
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
    await tester.tap(find.byKey(next));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('machine-name')), 'remote');
    await tester.pump();
    await tester.tap(find.byKey(const Key('wizard-add')));
    await tester.pumpAndSettle();
    final machine = await added;
    expect((machine?.name, machine?.socketPath, machine?.host), ('remote', '/tmp/porelod-remote.sock', ''));
    expect(there.checked, isEmpty);
    expect(there.ran, isEmpty);
  });
}
