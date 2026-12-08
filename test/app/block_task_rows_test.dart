import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/block_host.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/support/world.dart';

Map<String, dynamic> _row(String container, [Map<String, dynamic> more = const {}]) => {
  'name': container,
  'task': container,
  'project': 'p',
  'running': true,
  ...more,
};

void main() {
  late WindowBlockHost host;
  late String on;

  Future<void> open(List<Task> tasks) async {
    final served = FakeBackend(tasks);
    addTearDown(served.stop);
    final settings = Settings(MemorySettingsStore());
    final machines = Machines(settings, reach: (_) => served, tunnels: FakeTunnels());
    await machines.load();
    host = WindowBlockHost('b', machines: machines, shell: ShellModel(), settings: settings);
    addTearDown(machines.dispose);
    addTearDown(host.dispose);
    await pumpEventQueue();
    on = machines.current.name;
  }

  setUp(() => open([Task.from(_row('p-mine'))]));

  // Harm: the planner is told an end, an outcome or a landing the machine never gave, or none, and work that ended
  // stands as running for good.
  test('a task is told with its end, its outcome and where its work landed, as the machine gave them', () async {
    await open([
      Task.from(
        _row('p-ended', {
          'running': false,
          'run': 'run-7',
          'repository': 'r',
          'callerKey': 'offer-1',
          'rights': ['reply'],
          'agentEnded': {
            'at': '2026-11-12T14:10:05Z',
            'finished': true,
            'error': 'out of credit',
            'answer': 'Findings:',
            'unpushed': 3,
          },
          'ended': {'outcome': 'BLOCKED', 'why': 'needs a key', 'at': '2026-11-12T14:11:00Z'},
          'landed': [
            {'branch': 'main', 'ref': 'refs/heads/main', 'remote': 'https://forge.example/r.git', 'commit': 'c0ffee'},
            {'branch': 'other', 'commit': 7},
          ],
        }),
      ),
      Task.from(
        _row('p-runs', {
          'rights': ['push'],
        }),
      ),
      Task.from(_row('p-older', {'landed': <Object>[]})),
    ]);
    for (final rows in [host.tasks(on).value!, await host.readTasks(on)]) {
      final [ended, runs, older] = rows;
      expect(
        (ended.task.name, ended.running, ended.run, ended.repository, ended.callerKey, ended.mayPush),
        ('p-ended', false, 'run-7', 'r', 'offer-1', false),
      );
      final end = ended.agentEnd!;
      expect(
        (end.at, end.finished, end.error, end.lastAnswer, end.unpushed),
        ('2026-11-12T14:10:05Z', true, 'out of credit', 'Findings:', 3),
      );
      expect(
        (ended.outcome!.outcome, ended.outcome!.why, ended.outcome!.at),
        ('BLOCKED', 'needs a key', '2026-11-12T14:11:00Z'),
      );
      expect(
        [for (final each in ended.landed!) (each.branch, each.ref, each.remote, each.commit)],
        [('main', 'refs/heads/main', 'https://forge.example/r.git', 'c0ffee'), ('other', '', '', '')],
      );
      expect((runs.running, runs.agentEnd, runs.outcome, runs.landed, runs.mayPush), (true, null, null, null, true));
      expect(older.landed, isEmpty, reason: 'landed nowhere is not unknown');
      expect(older.mayPush, isNull);
    }
  });
}
