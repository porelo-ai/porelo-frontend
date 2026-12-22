@Tags(<String>['linux'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_mock/mock_daemon.dart';

import '../support/said.dart';

/// A start's own key and the tasks a reader reads, as Core's `Start` takes them.
void main() {
  late MockDaemon daemon;
  Map<String, dynamic>? asked;

  setUp(() async {
    daemon = MockDaemon();
    await daemon.start();
    asked = null;
    daemon.stream('Start', (parameters) async* {
      asked = parameters;
      yield <String, dynamic>{'exitCode': 0};
    });
  });
  tearDown(() => daemon.stop());

  Future<PoreloClient> connect() => PoreloClient.connect(Backend(socketPath: daemon.socketPath, label: 'mock'));

  test('a start gives its key and the tasks it reads', () async {
    await (await connect()).start(project: 'demo', callerKey: 'offer-1', readLanded: ['foo-1']).toList();
    expect(asked, <String, dynamic>{
      'project': 'demo',
      'callerKey': 'offer-1',
      'readLanded': ['foo-1'],
      'steps': true,
    });
  });

  test('a listed task gives back the key it was started with, and none as empty', () {
    expect(
      Task.from(said(contract.Task.fromJson, <String, dynamic>{'name': 'a', 'callerKey': 'offer-1'})).callerKey,
      'offer-1',
    );
    expect(Task.from(said(contract.Task.fromJson, <String, dynamic>{'name': 'a'})).callerKey, isEmpty);
  });

  test('a listed task gives the branches its work landed on as Porelo names them, none while it waits', () {
    final entry = <String, dynamic>{
      'branch': 'porelo/foo-1',
      'ref': 'refs/porelo/landed/foo-1/porelo/foo-1',
      'remote': 'origin/landed/foo-1/porelo/foo-1',
      'commit': 'a' * 40,
    };
    expect(
      Task.from(
        said(contract.Task.fromJson, <String, dynamic>{
          'name': 'a',
          'landed': [entry],
        }),
      ).landed!.map((each) => each.toJson()),
      [entry],
    );
    expect(
      Task.from(said(contract.Task.fromJson, <String, dynamic>{'name': 'a', 'landed': <Object>[]})).landed,
      isEmpty,
    );
  });
}
