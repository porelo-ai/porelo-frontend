// Linux only: it stands the mock daemon on a unix socket.
@Tags(<String>['linux'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_mock/mock_daemon.dart';

/// The starts under way, as List answers them, and their stop.
void main() {
  late MockDaemon daemon;

  setUp(() async {
    daemon = MockDaemon();
    await daemon.start();
    addTearDown(daemon.stop);
  });

  Future<PoreloClient> connect() => PoreloClient.connect(Backend(socketPath: daemon.socketPath, label: 'mock'));

  // Harm: a machine that says nothing of its starts reads as one where none is under way.
  test('starts a machine does not name are unsaid, and those it names are read whole', () async {
    contract.ListAnswer answer = const contract.ListAnswer(tasks: [], unrecognized: []);
    daemon.method('List', (_) => answer.toJson());
    final client = await connect();
    expect((await client.listing()).$3, isNull);
    answer = const contract.ListAnswer(
      tasks: [],
      unrecognized: [],
      starts: [
        contract.RunningStart(
          id: 's-1',
          project: 'checkout',
          task: 'schema',
          display: 'schema',
          agent: 'an-agent',
          mode: 'AGENT',
          callerKey: 'k-1',
          startedAt: '2026-01-01T00:00:00Z',
          state: 'FAILED',
          progress: 0.25,
          reason: 'start_failed',
          detail: ['No space left.'],
          refusal: contract.StartRefusal(name: 'SignInNeeded', parameters: {'agent': 'an-agent'}),
        ),
      ],
    );
    final start = (await client.listing()).$3!.single;
    expect((start.failed, start.callerKey, start.container), (true, 'k-1', null));
    expect((start.refusal, start.parameters['agent']), ('SignInNeeded', 'an-agent'));
    expect(start.detail, ['No space left.']);
  });

  // Harm: a stop reaches another start than the one it was pressed for.
  test('a stop names its start by the id', () async {
    Object? asked;
    daemon.method('StopStart', (parameters) {
      asked = parameters;
      return const contract.StopStartAnswer(outcome: 'ALREADY_OVER', detail: '').toJson();
    });
    final said = await (await connect()).stopStart('s-7');
    expect(asked, {'id': 's-7'});
    expect((said.stopped, said.over), (false, true));
  });
}
