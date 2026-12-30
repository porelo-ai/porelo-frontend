import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/commands.dart';
import 'package:porelo_frontend/src/app/host_runs.dart';
import 'package:porelo_frontend/src/app/host_session.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/ui/host_dialog.dart';
import 'package:porelo_frontend/src/ui/machines_page.dart';
import 'package:porelo_host/porelo_host.dart' as host;

import '../features/support/world.dart' show FakeBackend, World;
import '../support/host_process.dart';
import '../support/host_organization.dart';
import '../support/kept_host.dart';
import '../support/signed_host.dart';

void main() {
  // Harm: in the foo test *Prepare a machine…* was simply grey, its reason behind a hover, under an https organization.
  testWidgets('My machines says why it cannot prepare, with the next step, in words', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final settings = Settings(MemorySettingsStore());
    final machines = Machines(settings, reach: (_) => FakeBackend(const []), tunnels: RecordingTunnels());
    final access = await (HostFixture()..address = 'https://forge.example.org/acme/org').access(settings);
    addTearDown(() {
      machines.dispose();
      settings.dispose();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MachinesPage(
            machines: machines,
            onAdd: () {},
            onDetails: (_) {},
            onForget: (_) {},
            prepareServer: prepareServerCommand(open: () {}, access: access),
          ),
        ),
      ),
    );
    final said = find.byKey(const ValueKey('list-why machines host.prepare'));
    expect(tester.widget<Text>(said).data, contains('https://forge.example.org/acme/org'));
    expect(tester.widget<Text>(said).data, contains('porelo setup --organization'));
  });

  // Harm: closing progress cancels a machine setup, loses its row or starts a second command when reopened.
  testWidgets('closing a running preparation leaves its row and live protocol available', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final settings = Settings(MemorySettingsStore());
    final machines = Machines(settings, reach: (_) => FakeBackend(const []), tunnels: RecordingTunnels());
    final runs = HostRuns(machines, hostAccess: await HostFixture().access(settings));
    final process = HostProcess();
    var starts = 0;
    addTearDown(() {
      runs.dispose();
      machines.dispose();
      settings.dispose();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: ListenableBuilder(
              listenable: runs,
              builder: (_, _) => MachinesPage(
                machines: machines,
                hostRuns: runs,
                onAdd: () {},
                onDetails: (_) {},
                onForget: (_) {},
                onHostProtocol: (run) =>
                    unawaited(openHostRunDialog(context, run: run, hostRuns: runs, machines: machines)),
              ),
            ),
          ),
        ),
      ),
    );
    final run = runs.start(
      project: 'orchard',
      record: signedSetup,
      session: HostSession(
        executable: 'fake',
        arguments: const [],
        start: (_, _) async {
          starts++;
          return process;
        },
      ),
    );
    await World.settle(tester);
    expect(starts, 1);
    process.line(const host.Step('install', host.StepState.started, text: 'Installing the machine'));
    await World.settle(tester);
    await tester.tap(find.text('orchard'));
    await World.settle(tester);
    expect(find.textContaining('Installing the machine'), findsWidgets);
    await tester.tap(find.text('Close'));
    await World.settle(tester);
    expect(find.byType(HostDialog), findsNothing, reason: 'Close must work while the run goes on');
    expect(process.killed, isFalse);
    expect(run.running, isTrue);
    await tester.tap(find.text('orchard'));
    await World.settle(tester);
    expect(starts, 1, reason: 'opening a protocol must not start another command');
    await tester.tap(find.text('Close'));
    await World.settle(tester);
    process.line(const host.Step('play', host.StepState.refused, words: 'Stopped by the test'));
    process.end(65);
    await World.settle(tester);
    await run.finished;
    expect(settings.hostUp('orchard')!.protocol, isNotEmpty);
    expect(find.byKey(const ValueKey('host-preparing orchard')), findsOneWidget);
  });

  // Harm: opening a retained protocol must not start a second command or lose its refusal.
  testWidgets('the retained setup protocol remains visible without starting another command', (tester) async {
    final settings = Settings(MemorySettingsStore());
    final machines = Machines(settings, reach: (_) => FakeBackend(const []), tunnels: RecordingTunnels());
    final fixture = HostFixture();
    final access = await fixture.access(settings);
    final runs = HostRuns(machines, hostAccess: access);
    final process = HostProcess();
    var starts = 0;
    final session = HostSession(
      executable: 'fake',
      arguments: const [],
      start: (_, _) async {
        starts++;
        return process;
      },
    );
    final run = runs.start(project: 'orchard', record: signedSetup, session: session);
    process.line(const host.Step('up', host.StepState.refused, fix: 'The signed state was refused.'));
    process.end(65);
    await run.finished;
    final startsBefore = starts;
    addTearDown(() {
      runs.dispose();
      machines.dispose();
      settings.dispose();
    });
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: HostDialog(machines: machines, settings: settings, hostRuns: runs, existingRun: run),
      ),
    );
    await World.settle(tester);
    expect(starts, startsBefore);
    expect(find.byType(SelectableText), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  // Harm: the stop says to run the command above, and no command is there; or it stays through the next try.
  testWidgets('a run stopped because root is closed shows the command again', (tester) async {
    final settings = Settings(MemorySettingsStore());
    final machines = Machines(settings, reach: (_) => FakeBackend(const []), tunnels: RecordingTunnels());
    final access = await HostFixture().access(settings);
    final runs = HostRuns(machines, hostAccess: access);
    addTearDown(() {
      runs.dispose();
      machines.dispose();
      settings.dispose();
    });
    final process = HostProcess();
    final session = HostSession(executable: 'fake', arguments: const [], start: (_, _) async => process);
    final run = runs.start(project: 'orchard', record: signedSetup, session: session);
    process.line(const host.Step('ssh', host.StepState.refused, fix: '${host.rootStillClosed} Nothing changed.'));
    process.end(65);
    await run.finished;
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: HostDialog(machines: machines, settings: settings, hostRuns: runs, existingRun: run),
      ),
    );
    await World.settle(tester);
    expect(find.byKey(const Key('preparation-root-command')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // Harm: a refused key's run can only be tried again with the same wrong key, or refused by name; and letting a
  // run go that stands on the machine loses the record that takes it off.
  for (final kind in ['given', 'past its login']) {
    testWidgets('a run stopped for its key: $kind', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final settings = Settings(MemorySettingsStore());
      final machines = Machines(settings, reach: (_) => FakeBackend(const []), tunnels: RecordingTunnels());
      final runs = HostRuns(machines, hostAccess: await HostFixture().access(settings));
      addTearDown(() {
        runs.dispose();
        machines.dispose();
        settings.dispose();
      });
      final processes = <HostProcess>[];
      final session = HostSession(
        executable: 'fake',
        arguments: const [],
        start: (_, _) async {
          processes.add(HostProcess());
          return processes.last;
        },
      );
      final run = runs.start(project: 'orchard', record: signedSetup, session: session);
      await tester.pump();
      if (kind == 'past its login') {
        processes.last.line(const host.Step('ssh', host.StepState.done));
        processes.last.line(const host.Step('play', host.StepState.refused, fix: 'A task refused.'));
        processes.last.end(65);
        await run.finished;
        unawaited(runs.resume(run));
        await tester.pump();
      }
      processes.last.line(
        const host.Step(
          'ssh',
          host.StepState.refused,
          fix: '${host.hostKeyNotFiled}, so this try changed nothing on it.',
        ),
      );
      processes.last.end(69);
      await run.finished;
      await tester.pump();
      final handed = <HostPreparation>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => openHostRunDialog(
                context,
                run: run,
                hostRuns: runs,
                machines: machines,
                settings: settings,
                onEnterKeyAgain: handed.add,
              ),
              child: const Text('Open the protocol'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open the protocol'));
      await World.settle(tester);
      final another = find.byKey(const Key('preparation-another-key'));
      if (kind != 'given') {
        expect(another, findsNothing);
        expect(run.problem, contains('removes its setup'), reason: 'what stands on the machine is still said');
        await tester.pumpWidget(const SizedBox.shrink());
        return;
      }
      expect(find.byKey(const Key('preparation-key-refused')), findsOneWidget, reason: 'said on reopening');
      expect(run.problem, isNot(contains('removes its setup')), reason: 'nothing of it stands there');
      expect(run.problem, isNot(contains('..')));
      expect(find.text('Prepare the machine again'), findsNothing, reason: 'it would be refused the same way');
      await tester.tap(another);
      await World.settle(tester);
      expect(handed, [same(run)], reason: 'the setup wizard takes it, at its key');
      expect(find.byType(HostDialog), findsNothing, reason: 'the protocol makes way for the wizard');
      expect(runs.of('orchard'), same(run), reason: 'let go only once a new one starts');
      expect(settings.hostUp('orchard'), isNotNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  // Harm: reopened by someone no longer a Machine Admin, the dialog throws while it draws.
  testWidgets('a run stopped for root, reopened without the right to prepare, draws and shows no command', (
    tester,
  ) async {
    final settings = Settings(MemorySettingsStore());
    final machines = Machines(settings, reach: (_) => FakeBackend(const []), tunnels: RecordingTunnels());
    final fixture = HostFixture();
    final access = await fixture.access(settings);
    final runs = HostRuns(machines, hostAccess: access);
    addTearDown(() {
      runs.dispose();
      machines.dispose();
      settings.dispose();
    });
    final process = HostProcess();
    final session = HostSession(executable: 'fake', arguments: const [], start: (_, _) async => process);
    final run = runs.start(project: 'orchard', record: signedSetup, session: session);
    process.line(const host.Step('ssh', host.StepState.refused, fix: '${host.rootStillClosed} Nothing changed.'));
    process.end(65);
    await run.finished;
    fixture.admin = false;
    await access.readAgain();
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: HostDialog(machines: machines, settings: settings, hostRuns: runs, existingRun: run),
      ),
    );
    await World.settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('preparation-root-command')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // Harm: a person watching a long run reads old steps and takes it for stuck, or is pulled away from one they
  // scrolled up to read.
  testWidgets('a running list stays at its end until the person scrolls up', (tester) async {
    final settings = Settings(MemorySettingsStore());
    final machines = Machines(settings, reach: (_) => FakeBackend(const []), tunnels: RecordingTunnels());
    final runs = HostRuns(machines, hostAccess: await HostFixture().access(settings));
    final process = HostProcess();
    final session = HostSession(executable: 'fake', arguments: const [], start: (_, _) async => process);
    final run = runs.start(project: 'orchard', record: signedSetup, session: session);
    addTearDown(() {
      process.end(0);
      runs.dispose();
      machines.dispose();
      settings.dispose();
    });
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: HostDialog(machines: machines, settings: settings, hostRuns: runs, existingRun: run),
      ),
    );
    await World.settle(tester);
    ScrollPosition list() => tester
        .state<ScrollableState>(
          find.descendant(of: find.byKey(const Key('following-output')), matching: find.byType(Scrollable)).first,
        )
        .position;
    for (var step = 0; step < 60; step++) {
      process.line(host.Step('step$step', host.StepState.done, text: 'Step number $step'));
    }
    await World.settle(tester);
    expect(list().maxScrollExtent, greaterThan(0));
    expect(list().pixels, list().maxScrollExtent);
    list().jumpTo(0);
    await tester.pump();
    process.line(const host.Step('later', host.StepState.done, text: 'A later step'));
    await World.settle(tester);
    expect(list().pixels, 0);
  });

  // Harm: a setup that never started, refused for its identity, opens on an empty protocol that says nothing.
  testWidgets("a run that did not start shows why in its dialog", (tester) async {
    final settings = Settings(MemorySettingsStore());
    final machines = Machines(settings, reach: (_) => FakeBackend(const []), tunnels: RecordingTunnels());
    addTearDown(() {
      machines.dispose();
      settings.dispose();
    });
    final run = HostPreparation(
      project: 'orchard',
      session: HostSession(executable: 'fake', arguments: const [])..state = HostRunState.refused,
      record: signedSetup,
    )..problem = 'Setup of orchard did not start: Your Porelo-Vault is shut: open it, then try again.';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HostDialog(machines: machines, settings: settings, existingRun: run),
        ),
      ),
    );
    await World.settle(tester);
    expect(find.textContaining('did not start: Your Porelo-Vault is shut'), findsOneWidget);
  });
}
