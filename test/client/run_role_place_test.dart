@Tags(<String>['linux'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/common.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_mock/mock_daemon.dart';

/// The place a run works at and the rights it holds there, handed to Porelo's Start as the planner's order names them.
void main() {
  late MockDaemon daemon;

  setUp(() async {
    daemon = MockDaemon();
    await daemon.start();
  });
  tearDown(() => daemon.stop());

  Future<PoreloClient> connect() => PoreloClient.connect(Backend(socketPath: daemon.socketPath, label: 'mock'));

  const place = <String, Object?>{
    'gatePush': <String, Object?>{'repository': 'porelo', 'name': 'porelo-demo-porelo'},
  };

  // Harm: a task reading another task's work starts at another place than the planner read, or holding the rights of
  // one on its own work.
  test('the rights and the place reach Start unchanged, and nothing of them where the order names none', () async {
    final asked = <Map<String, dynamic>>[];
    daemon.stream('Start', (parameters) async* {
      asked.add(parameters);
      yield <String, dynamic>{'exitCode': 0};
    });
    final client = await connect();
    await client
        .start(project: 'demo', rights: const ['reply', 'openThreads'], place: contract.Place.fromJson(place))
        .toList();
    await client.start(project: 'demo').toList();

    expect(asked.first, <String, dynamic>{
      'project': 'demo',
      'place': place,
      'rights': ['reply', 'openThreads'],
      'steps': true,
    });
    expect(asked.last.containsKey('rights') || asked.last.containsKey('place'), isFalse);
  });
}
