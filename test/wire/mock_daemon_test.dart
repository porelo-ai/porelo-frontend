// Linux only: it stands a daemon on a unix socket, which dart:io cannot open on Windows.
@Tags(<String>['linux'])
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/egress.dart' show EgressContract;
import 'package:porelo_contracts_daemon/task_control.dart';
import 'package:porelo_frontend/src/wire/backend.dart';
import 'package:porelo_frontend/src/wire/daemon_transport.dart';
import 'package:porelo_mock/mock_daemon.dart';

/// The stand-in every client test talks to, asked by the generated clients: where it answered otherwise than a daemon,
/// those tests would be green over a window no daemon understands.
void main() {
  late MockDaemon daemon;
  late DaemonTransport transport;

  setUp(() async {
    daemon = MockDaemon();
    await daemon.start();
    addTearDown(daemon.stop);
    transport = DaemonTransport(
      Backend(socketPath: daemon.socketPath, label: 'mock'),
      within: const Duration(seconds: 10),
    );
  });

  Future<Object?> once(String contract, String call) =>
      Caller(transport).once<Object?>(contract, call, const {}, (document, _) => document);
  Stream<Object?> stream(String contract, String call) =>
      Caller(transport).stream<Object?>(contract, call, const {}, (document, _) => document);
  Matcher refused(String name, int status) =>
      isA<ContractError>().having((each) => each.name, 'name', name).having((each) => each.status, 'status', status);

  test('it says what it is and names every contract it serves', () async {
    daemon.version = '9.9';
    final info = await TaskControlClient(transport).info(const InfoRequest());
    expect((info.vendor, info.product, info.version), ('fuin.org', 'Porelo', '9.9'));
    expect(info.contracts.map((each) => each.contract), containsAll(['TaskControl', 'Gate', 'Vault']));
  });

  test('a call it was given none of, one of no contract and one under another contract are not there', () async {
    daemon.method('List', (_) => {'tasks': <Object?>[]});
    expect(await once('TaskControl', 'List'), {'tasks': <Object?>[]});
    for (final (contract, call) in [('TaskControl', 'Agents'), ('TaskControl', 'Nothing'), ('Gate', 'List')]) {
      await expectLater(once(contract, call), throwsA(refused('MethodNotFound', 404)), reason: '$contract/$call');
    }
  });

  test('a function taken out is not there and not named, and what is asked is counted', () async {
    daemon
      ..offered = {'TaskControl'}
      ..method('List', (_) => {'tasks': <Object?>[]})
      ..method('Pending', (_) => {'pushes': <Object?>[]});
    final client = TaskControlClient(transport);
    expect((await client.describe(const DescribeRequest())).functions, ['TaskControl']);
    expect((await client.info(const InfoRequest())).contracts.map((each) => each.contract), ['TaskControl']);
    await once('TaskControl', 'List');
    await expectLater(once('Gate', 'Pending'), throwsA(refused('MethodNotFound', 404)));
    expect(daemon.asked, {'TaskControl/Describe': 1, 'TaskControl/Info': 1, 'TaskControl/List': 1, 'Gate/Pending': 1});
  });

  test('an input of a function taken out is refused by its name, and one that asks for nothing is not', () async {
    daemon
      ..offered = {'TaskControl', 'Projects'}
      ..method('CanStart', (_) => <String, Object?>{});
    Future<String?> refusedInput(Map<String, Object?> given) async {
      try {
        await Caller(transport).once<Object?>('TaskControl', 'CanStart', given, (document, _) => document);
        return null;
      } on ContractError catch (refusal) {
        expect(refusal.name, 'InvalidParameter');
        return refusal.parameters['parameter'] as String?;
      }
    }

    expect(
      await refusedInput({
        'noGate': true,
        'credentials': ['a'],
      }),
      'credentials',
    );
    expect(await refusedInput({'noGate': true, 'credentials': null}), isNull);
    expect(await refusedInput({'noGate': true, 'credentials': <String>[]}), 'credentials');
    expect(await refusedInput({}), 'noGate');
    expect(await refusedInput({'readOnly': true}), isNull);
    expect(await refusedInput({'readOnly': true, 'branch': 'main'}), 'branch');
    daemon.offered.add('Gate');
    expect(await refusedInput({}), isNull);
  });

  test('a stream comes as it is pushed, and ends with its last answer', () async {
    final pushed = StreamController<Map<String, dynamic>>();
    daemon.pushes('Watch', (_) => pushed.stream);
    final got = StreamIterator(stream('TaskControl', 'Watch'));
    for (final n in [1, 2]) {
      pushed.add({'n': n});
      expect(await got.moveNext(), isTrue);
      expect(got.current, {'n': n});
    }
    await pushed.close();
    expect(await got.moveNext(), isTrue);
    expect(await got.moveNext(), isFalse);
  });

  test('a call that only streams refuses one answer', () async {
    daemon.pushes('Prompts', (_) => const Stream.empty());
    await expectLater(
      once(EgressContract.name, 'Prompts'),
      throwsA(isA<ContractError>().having((e) => e.name, 'name', 'StreamRequired')),
    );
  });

  test('one answer asked of a call that also streams is its last', () async {
    daemon.stream(
      'Watch',
      (_) => Stream.fromIterable([
        for (var n = 1; n < 4; n++) {'n': n},
      ]),
    );
    expect(await once(TaskControlContract.name, 'Watch'), {'n': 3});
  });

  test('a refusal comes before the first answer and after it', () async {
    daemon.stream('Watch', (_) async* {
      yield {'n': 1};
      yield {'n': 2};
      throw const MockRefusal('NoSuchTask', {'task': 'a'});
    });
    await expectLater(
      stream('TaskControl', 'Watch'),
      emitsInOrder([
        {'n': 1},
        emitsError(isA<ContractError>().having((each) => each.name, 'name', 'NoSuchTask')),
      ]),
    );
    daemon.fails('Watch', 'NoSuchTask', {'task': 'a'});
    await expectLater(stream('TaskControl', 'Watch'), emitsError(refused('NoSuchTask', 404)));
  });

  test('a connection cut, one hung up on and one left are seen as such', () async {
    daemon.hangUpOn.add('List');
    await expectLater(once('TaskControl', 'List'), throwsA(isNot(isA<ContractError>())));

    final pushed = StreamController<Map<String, dynamic>>();
    addTearDown(pushed.close);
    daemon.pushes('Watch', (_) => pushed.stream);
    final reading = stream('TaskControl', 'Watch').listen((_) {});
    await _until(() => daemon.openConnections == 1);
    await reading.cancel();
    await _until(() => daemon.openConnections == 0);

    daemon.stream('Watch', (_) async* {
      yield {'n': 1};
      yield {'n': 2};
      daemon.severConnections();
      yield {'n': 3};
    });
    await expectLater(
      stream('TaskControl', 'Watch'),
      emitsInOrder([
        {'n': 1},
        emitsError(isNot(isA<ContractError>())),
      ]),
    );
  });
}

Future<void> _until(bool Function() holds) async {
  for (var i = 0; !holds(); i++) {
    if (i > 200) fail('waited too long');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}
