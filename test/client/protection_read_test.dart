// Linux only: it stands the mock daemon on a unix socket.
@Tags(<String>['linux'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_mock/machine.dart';
import 'package:porelo_mock/mock_daemon.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;

/// What the machine says of a task's protection, read over a real socket.
void main() {
  late MockDaemon daemon;
  late MockMachine machine;
  late FleetBackend backend;

  setUp(() async {
    daemon = MockDaemon();
    await daemon.start();
    machine = MockMachine(daemon, pace: Duration.zero);
    backend = PoreloBackend(Backend(socketPath: daemon.socketPath, label: 'mock'));
    await backend.open();
  });

  tearDown(() async {
    await machine.close();
    await daemon.stop();
  });

  // Harm: a task whose machine leaves the word out passes for one that Porelo protects in full.
  test('a task is weaker where its machine says so, and where it says nothing', () async {
    final name = machine.tasks.first.name;
    Future<Task> read() async => (await backend.tasks()).firstWhere((each) => each.name == name);
    expect((await read()).weaker, isFalse);

    machine.tasks.first
      ..runtime = 'microsandbox'
      ..lacks = ['gate'];
    final weaker = await read();
    expect(weaker.weaker, isTrue);
    expect(weaker.runtime, 'microsandbox');
    expect(weaker.lacks, ['gate']);

    daemon.method(
      'List',
      (_) => {
        'tasks': [
          for (final each in machine.tasks)
            each.listed(startAction: 'RUNNING', handInLimit: 1, takeOutLimit: 1).toJson()..remove('weaker'),
        ],
        'unrecognized': <String>[],
      },
    );
    expect((await backend.tasks()).map((each) => each.weaker), everyElement(isTrue));
  });

  // Harm: the notice comes before every start, or a start that never showed it takes it away for good.
  test('the notice stands until a start names it, and a start without its name leaves it', () async {
    machine.runtimeNotice = const contract.RuntimeNotice(runtime: 'microsandbox', lacks: ['gate'], id: 'n-1');
    Future<RuntimeNotice?> due() async => (await backend.canStart(project: 'checkout')).runtimeNotice;
    Future<void> start(String task, String? shown) =>
        backend.startTask(task: task, project: 'checkout', runtimeNoticeShown: shown).drain<void>();
    final notice = await due();
    expect((notice?.runtime, notice?.id), ('microsandbox', 'n-1'));
    expect(notice?.lacks, ['gate']);
    await start('first', null);
    expect((await due())?.id, 'n-1');
    await start('second', notice!.id);
    expect(await due(), isNull);
  });
}
