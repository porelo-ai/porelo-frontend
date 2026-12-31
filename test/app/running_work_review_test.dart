import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/gate.dart';
import 'package:porelo_frontend/src/app/hand_in.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/narrowing.dart';
import 'package:porelo_frontend/src/app/running_work.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/take_out.dart';
import 'package:porelo_frontend/src/app/widening.dart';

import '../features/support/world.dart';
import '../support/said.dart';

/// A machine whose gate can stop answering.
class _Machine extends FakeBackend {
  _Machine(super.tasks);

  bool gateFails = false;

  @override
  Future<GateState> gateOf(String projectFile, {String? repository}) async =>
      gateFails ? throw const DaemonRefusal('Failed') : super.gateOf(projectFile);
}

/// No test here opens a terminal.
Future<({bool started, int? code})> _noTerminal({
  required String title,
  required String explanation,
  required Machine machine,
  required List<String> command,
  bool forwardsALoginReply = false,
  String? stillWorking,
  String? cancel,
  Future<String?> Function()? whatCameOfIt,
}) async => (started: false, code: null);

/// Opening the review of a task's own waiting push from the task.
void main() {
  /// A window on one machine whose project names no repository, so its pushes name none, and whose task `migrate` works
  /// in [repository].
  Future<({RunningWork running, Gate gate, _Machine backend, Task task, String Function() status})> open(
    String repository,
  ) async {
    final backend = _Machine(<Task>[
      for (final task in World.work)
        if (task.task == 'migrate')
          Task.from(said(contract.Task.fromJson, <String, dynamic>{...wire(task), 'repository': repository}))
        else
          task,
    ])..nodeId = 'here';
    final settings = Settings(MemorySettingsStore());
    await settings.load();
    final machines = Machines(settings, reach: (_) => backend, tunnels: FakeTunnels());
    final fleet = machines.of(machines.current);
    await fleet.untilAsked();
    await pumpEventQueue();
    final gate = Gate();
    final shell = ShellModel();
    final narrowing = Narrowing();
    final widening = Widening();
    final handing = HandingIn();
    final handIns = HandInRecord();
    final takingOut = TakingOut();
    addTearDown(() {
      for (final each in [gate, shell, narrowing, widening, handing, handIns, takingOut]) {
        each.dispose();
      }
      machines.dispose();
      settings.dispose();
    });
    final running = RunningWork(
      machines: machines,
      shell: shell,
      gate: gate,
      narrowing: narrowing,
      widening: widening,
      handing: handing,
      handIns: handIns,
      takingOut: takingOut,
      askWhichFileToTakeOut: (_, _, _) async => false,
      chooseWhereToSave: (_, {required wanted}) async => null,
      notWatchedYet: ([_]) {},
      open: () => true,
      pickAFile: ({title}) async => null,
      askHowToEnforce: (_) async => null,
      whatEnforcementDid: (_, _) => '',
      openTheChat: (_, _) {},
      showPeers: ({
        required backend,
        required task,
        required mailboxes,
        required sameProject,
        required called,
      }) async {},
      askWhichFileToTakeBack: (_, _) async => null,
      askWordsForTheInbox: (_) async => null,
      showNarrowing: (_, {required onConsider, required onApply}) async {},
      showWidening: (_, {required onConsider, required onApply}) async {},
      terminal: _noTerminal,
      askToStartTheRefusedKeyCommand: (_, _) async => false,
    );
    return (
      running: running,
      gate: gate,
      backend: backend,
      task: fleet.tasks.firstWhere((task) => task.task == 'migrate'),
      status: () => fleet.status,
    );
  }

  test("a push without a repository named is the review of work in the project's own", () async {
    final o = await open('');
    await o.running.reviewOf(o.task);
    expect(o.gate.looking?.name, 'migrate');
  });

  // Harm: the person approves the work of another repository, taken for this task's.
  test('a push without a repository named is not the review of work in another repository', () async {
    final o = await open('libs');
    await o.running.reviewOf(o.task);
    expect(o.gate.looking, isNull);
    expect(o.status(), contains('no longer waits for review'));
  });

  // Harm: work that still waits is said to be decided, because its gate did not answer.
  test('a gate that could not be read is not said to hold nothing of the work', () async {
    final o = await open('');
    o.backend.gateFails = true;
    await o.running.reviewOf(o.task);
    expect(o.gate.problem, isNotNull);
    expect(o.status(), isNot(contains('no longer waits')));
  });
}
