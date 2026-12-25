import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/operations.dart';
import 'package:porelo_frontend/src/app/session.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/start_run.dart';
import 'package:porelo_frontend/src/app/start_work.dart';

import '../features/support/world.dart' show FakeBackend;
import '../support/signed_host.dart' show RecordingTunnels;

/// When a start that failed can be tried again.
void main() {
  const vm = Machine(name: 'vm', kind: 'unix', socketPath: '/run/vm.sock');

  /// A start in [mode] on a machine that has said what it runs, which failed.
  Future<({Machines machines, StartRun run, String operation})> failed(Mode mode) async {
    final backend = FakeBackend(const <Task>[]);
    final settings = Settings(MemorySettingsStore());
    addTearDown(settings.dispose);
    await settings.load();
    final machines = Machines(settings, reach: (_) => backend, tunnels: RecordingTunnels());
    addTearDown(machines.dispose);
    await machines.load();
    await machines.add(vm);
    await machines.watching(vm)!.connect();
    final operations = Operations();
    addTearDown(operations.dispose);
    final shell = ShellModel();
    addTearDown(shell.dispose);
    final sessions = Sessions();
    addTearDown(sessions.dispose);
    final starting = StartWork();
    addTearDown(starting.dispose);
    final run = StartRun(
      machines: machines,
      operations: operations,
      starting: starting,
      shell: shell,
      sessions: sessions,
      signInOn: (signIn, _) => signIn,
      notWatchedYet: (_) {},
      showNewTerminal: (_, _) {},
      openSession: (_, _) {},
      refusedLate: (_) {},
      changed: () {},
      open: () => true,
    );
    addTearDown(run.dispose);
    await starting.open(backend, backend.theProjectsItHas.first);
    if (starting.repository == null && starting.offeredRepositories.isNotEmpty) {
      starting.chooseRepository(starting.offeredRepositories.first);
    }
    starting
      ..chooseMode(mode)
      ..chooseAgent('an-agent')
      ..prompt = 'Do it'
      ..callIt('nightly');
    await pumpEventQueue();
    expect(run.begin(vm), isTrue, reason: '${starting.repositoryProblem} ${starting.taskProblem}');
    backend.launch.addError(const OperationFailed(1));
    await backend.launch.close();
    await pumpEventQueue();
    return (machines: machines, run: run, operation: operations.all.single.id);
  }

  // Harm: the button stands there and does nothing, without a word.
  test('not on a machine forgotten since', () async {
    final it = await failed(Mode.agent);
    expect(it.run.canTryAgain(it.operation), isTrue);
    await it.machines.forget(vm);
    expect(it.run.canTryAgain(it.operation), isFalse);
  });

  // Harm: the name of a task that stands is offered for a second one while the machine is only being reached.
  test('an unattended one not before the machine, reached again, said what it runs', () async {
    final it = await failed(Mode.unattended);
    expect(it.run.canTryAgain(it.operation), isTrue);
    final reached = it.machines.watching(vm)!.connect();
    expect(it.run.canTryAgain(it.operation), isFalse);
    await reached;
    await pumpEventQueue();
    expect(it.run.canTryAgain(it.operation), isTrue);
  });
}
