@Tags(<String>['linux'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_mock/mock_daemon.dart';

import '../support/said.dart';

/// A task that reads every repository of its project and hands back a result file, as Core says it.
void main() {
  late MockDaemon daemon;

  setUp(() async {
    daemon = MockDaemon();
    await daemon.start();
  });
  tearDown(() => daemon.stop());

  Future<PoreloClient> connect() => PoreloClient.connect(Backend(socketPath: daemon.socketPath, label: 'mock'));

  test('a start over every repository asks for it and for its result file, with no repository', () async {
    Map<String, dynamic>? asked;
    daemon.stream('Start', (parameters) async* {
      asked = parameters;
      yield <String, dynamic>{'exitCode': 0};
    });
    await (await connect()).start(project: 'demo', allRepositories: true, result: 'idea.json').toList();
    expect(asked, <String, dynamic>{'project': 'demo', 'allRepositories': true, 'result': 'idea.json', 'steps': true});
  });

  test('CanStart is asked about every repository where the start is', () async {
    Map<String, dynamic>? asked;
    daemon.method('CanStart', (parameters) {
      asked = parameters;
      return said(contract.CanStartAnswer.fromJson, <String, dynamic>{'ready': true}).toJson();
    });
    await (await connect()).canStart(project: 'demo', agent: 'pi', allRepositories: true);
    expect(asked, <String, dynamic>{'project': 'demo', 'agent': 'pi', 'allRepositories': true});
  });

  test('an end names the result file and how it stood', () {
    final ended = AgentEnded.from(
      said(contract.AgentEnded.fromJson, <String, dynamic>{
        'at': '2026-11-11T12:00:00Z',
        'finished': true,
        'result': <String, dynamic>{'name': 'idea.json', 'state': 'handed', 'bytes': 812},
      }),
    );
    expect(ended.result?.name, 'idea.json');
    expect(ended.result?.state, ResultState.handed);
    expect(ended.result?.bytes, 812);
    expect(
      AgentEnded.from(said(contract.AgentEnded.fromJson, <String, dynamic>{'at': 'x', 'finished': true})).result,
      isNull,
    );
  });

  for (final state in <(String, ResultState)>[
    ('handed', ResultState.handed),
    ('missing', ResultState.missing),
    ('too-large', ResultState.tooLarge),
    ('unreadable', ResultState.unreadable),
  ]) {
    test('the state ${state.$1} is read as such', () {
      expect(
        TaskResult.from(said(contract.TaskResult.fromJson, <String, dynamic>{'name': 'idea.json', 'state': state.$1}))
            .state,
        state.$2,
      );
    });
  }

  test('a state the window does not know is kept as such, not taken for handed', () {
    final ended = AgentEnded.from(
      said(contract.AgentEnded.fromJson, <String, dynamic>{
        'at': 'x',
        'finished': true,
        'result': <String, dynamic>{'name': 'idea.json', 'state': 'eaten', 'bytes': 0},
      }),
    );
    expect(ended.result?.state, ResultState.unknown);
  });

  test('the result is asked of the ended task, with its content', () async {
    Map<String, dynamic>? asked;
    daemon.method('Result', (parameters) {
      asked = parameters;
      return <String, dynamic>{'name': 'idea.json', 'state': 'handed', 'bytes': 2, 'content': '{}'};
    });
    final result = await (await connect()).result('idea-1');
    expect(asked, <String, dynamic>{'task': 'idea-1'});
    expect(result.state, ResultState.handed);
    expect(result.content, '{}');
  });

  test('a machine without Result says so', () async {
    await expectLater((await connect()).result('idea-1'), throwsA(isA<FeatureNotSupported>()));
  });
}
