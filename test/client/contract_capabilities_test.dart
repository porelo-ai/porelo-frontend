// Linux only: it stands a daemon on a unix socket, which dart:io cannot open on Windows.
@Tags(<String>['linux'])
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_mock/mock_daemon.dart';

import '../support/said.dart';

/// What a machine says it offers, read once for each connection.
void main() {
  late MockDaemon daemon;
  late Backend backend;

  setUp(() async {
    daemon = MockDaemon();
    await daemon.start();
    addTearDown(daemon.stop);
    backend = Backend(socketPath: daemon.socketPath, label: 'orchard');
  });

  Future<ContractCapabilities> described() async => (await PoreloClient.connect(backend)).info.capabilities;

  // Harm: the window asks a machine for what it does not have, or leaves out what it has.
  test('a function is offered where the machine names it, the core always', () async {
    daemon.offered = {'TaskControl', 'Gate'};
    final said = await described();
    expect(
      [
        for (final each in ['TaskControl', 'Gate', 'Vault']) said.offers(each),
      ],
      [true, true, false],
    );

    daemon.method('Describe', (_) => {'functions': <String>[], 'protections': <String>[]});
    final none = await described();
    expect(
      [
        for (final each in ['TaskControl', 'Gate']) none.offers(each),
      ],
      [true, false],
    );
  });

  // Harm: a protection the window has no words for is dropped, and nobody learns of it.
  test('the protections come as the machine names them, an unknown one too', () async {
    daemon.protections = ['gate', 'moat'];
    expect((await described()).protections, {'gate', 'moat'});
  });

  // Harm: a machine that cannot say what it offers is worked with as if it offered everything.
  test('a machine without Describe is one this window cannot use', () async {
    daemon.remove('Describe');
    await expectLater(PoreloClient.connect(backend), throwsStateError);

    final model = FleetModel(PoreloBackend(backend));
    addTearDown(model.dispose);
    await model.connect();
    expect(model.reachability, Reachability.incompatible);
    expect(model.status, contains('does not say what it offers'));
  });

  // Harm: the machine stays at "connecting" for good, with no word and no further try.
  test('a machine that fails to say it, or says it unreadably, is tried again', () async {
    final model = FleetModel(PoreloBackend(backend), retryAfter: const Duration(hours: 1));
    addTearDown(model.dispose);
    daemon.fails('Describe', 'Failed', {'message': 'not now'});
    await model.connect();
    expect(model.reachability, Reachability.unreachable);

    daemon.method('Describe', (_) => {'functions': 'all'});
    await model.connect();
    expect(model.reachability, Reachability.unreachable);
  });

  // Harm: what a machine offered before it was exchanged is still asked of the one that answers now.
  test('each connection reads it again', () async {
    final model = FleetModel(PoreloBackend(backend));
    addTearDown(model.dispose);
    expect(model.offers('Gate'), isTrue, reason: 'not known yet');
    daemon
      ..method('Projects', (_) => {'projects': <Object?>[]})
      ..method('List', (_) => {'tasks': <Object?>[]});
    await model.connect();
    expect(model.offers('Gate'), isTrue);
    daemon.offered = {'TaskControl'};
    await model.connect();
    expect((model.offers('Gate'), model.offers('TaskControl')), (false, true));
    expect(daemon.asked['TaskControl/Describe'], 2);
  });

  // Harm: a Porelo exchanged behind a standing connection is worked with as the one before, or a protection that could
  // not be probed in time is said to be missing for as long as the connection stands.
  test('asked anew, other protections are taken and other functions connect anew', () async {
    final model = FleetModel(PoreloBackend(backend));
    addTearDown(model.dispose);
    daemon
      ..protections = []
      ..method('Projects', (_) => {'projects': <Object?>[]})
      ..method('List', (_) => {'tasks': <Object?>[]});
    await model.connect();
    daemon.protections = ['gate'];
    await model.readCapabilities();
    expect(model.capabilities?.protections, {'gate'});
    expect(daemon.asked['TaskControl/Info'], 1);

    daemon.offered = {'TaskControl'};
    await model.readCapabilities();
    expect(model.offers('Gate'), isFalse);
    expect(daemon.asked['TaskControl/Info'], 2);

    // Asked twice at once, the later answer holds, whichever comes first.
    final first = Completer<Map<String, dynamic>>();
    var times = 0;
    daemon.method(
      'Describe',
      (_) => times++ == 0
          ? first.future
          : {
              'functions': ['TaskControl'],
              'protections': ['memory_limit'],
            },
    );
    final slow = model.readCapabilities();
    while (times == 0) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    await model.readCapabilities();
    first.complete({
      'functions': ['TaskControl'],
      'protections': <String>[],
    });
    await slow;
    expect(model.capabilities?.protections, {'memory_limit'});

    daemon.fails('Describe', 'Failed', {'message': 'not now'});
    await model.readCapabilities();
    expect((model.reachability, model.offers('Gate')), (Reachability.connected, false));
  });

  group('after a start', () {
    late StreamController<Map<String, dynamic>> watch;
    late FleetModel model;

    Map<String, Object?> task(
      String name, {
      required bool running,
      String since = '2026-01-01T10:00:00Z',
      String activity = 'WORKING',
    }) => {
      'name': name,
      'project': 'shop',
      'securityClass': 'guarded',
      'helpers': 0,
      'state': running ? 'Up' : 'Exited',
      'running': running,
      'since': since,
      'activity': activity,
    };

    int asked() => daemon.asked['TaskControl/Describe'] ?? 0;

    Future<void> until(bool Function() holds, String what) async {
      for (var i = 0; !holds(); i++) {
        if (i == 500) fail('never: $what');
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    }

    /// Connects with one task running and one that does not, and a second question [again] after a start.
    Future<void> connect(Duration again) async {
      watch = StreamController<Map<String, dynamic>>();
      daemon
        ..protections = []
        ..pushes('Watch', (_) => watch.stream)
        ..method('Projects', (_) => {'projects': <Object?>[]})
        ..method(
          'List',
          (_) => said(contract.ListAnswer.fromJson, {
            'tasks': [task('one', running: true), task('two', running: false)],
          }).toJson(),
        );
      model = FleetModel(PoreloBackend(backend), retryAfter: Duration.zero, protectionsAgainAfter: again);
      addTearDown(model.dispose);
      await model.connect();
      expect(model.tasks, hasLength(2));
    }

    /// Has the machine push [tasks], and waits until the window took them.
    Future<void> listed(List<Map<String, Object?>> tasks) async {
      final before = model.tasks;
      watch.add(said(contract.WatchAnswer.fromJson, {'tasks': tasks}).toJson());
      await until(() => !identical(model.tasks, before), 'the list arrives');
    }

    // Harm: a task is said to run without a protection its start has given the machine back, or one the machine has lost
    // is never said beside the tasks that run without it.
    test('the protections are asked at once, wherever the start was made', () async {
      await connect(const Duration(hours: 1));
      final onConnecting = asked();
      daemon.protections = ['gate'];
      await listed([task('one', running: true), task('two', running: false)]);
      await listed([task('one', running: false), task('two', running: false)]);
      await listed([task('one', running: false), task('two', running: true)]);
      await until(() => model.capabilities!.protections.contains('gate'), 'a protection the start gave back is taken');
      expect(asked(), onConnecting + 1, reason: 'the lists before brought no start');

      daemon.protections = [];
      await listed([task('one', running: false), task('two', running: true, since: '2026-01-01T11:00:00Z')]);
      await until(() => model.capabilities!.protections.isEmpty, 'one lost at a start between two lists is taken');

      final before = asked();
      await listed([task('one', running: true, since: 'later', activity: 'ENDED')]);
      await until(() => asked() == before + 1, 'a start whose run has ended by the time it is listed');
      await listed([task('one', running: true, since: 'later')]);
      await until(() => asked() == before + 2, 'a run begun again in a container still up');
    });

    // Harm: the machine repeats an answer from before the start, and its warning stays for as long as the task runs.
    test('an answer from before the start is corrected by a second question', () async {
      await connect(const Duration(milliseconds: 400));
      final onConnecting = asked();
      await listed([task('one', running: true), task('two', running: true)]);
      await until(() => asked() == onConnecting + 1, 'the first question');
      daemon.protections = ['gate'];
      expect(model.capabilities?.protections, isEmpty);
      await until(() => model.capabilities!.protections.contains('gate'), 'the second question');
      await Future<void>.delayed(const Duration(milliseconds: 600));
      expect(asked(), onConnecting + 2, reason: 'nothing is asked after it');
    });

    // Harm: many starts, or a machine that is gone, leave questions behind that nobody waits for.
    test('a further start moves the second question, and losing the machine drops it', () async {
      await connect(const Duration(seconds: 2));
      final onConnecting = asked();
      await listed([task('one', running: true), task('two', running: true)]);
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      await listed([task('one', running: true), task('two', running: true), task('three', running: true)]);
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      expect(asked(), onConnecting + 2, reason: 'one question for each start, and no second one yet');
      await until(() => asked() == onConnecting + 3, 'one second question for both');

      await listed([task('one', running: true)]);
      await listed([task('one', running: true), task('two', running: true)]);
      await until(() => asked() == onConnecting + 4, 'the question of the last start');
      daemon.severConnections();
      await until(() => model.reachability == Reachability.unreachable, 'the machine is lost');
      daemon
        ..severed = false
        ..pushes('Watch', (_) => const Stream.empty());
      await model.connect();
      expect(model.reachability, Reachability.connected, reason: model.status);
      await Future<void>.delayed(const Duration(milliseconds: 2500));
      expect(asked(), onConnecting + 5, reason: 'connecting asks, and nothing is left from before');
    });
  });
}
