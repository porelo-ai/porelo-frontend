// Linux only: it stands the mock daemon on a unix socket.
@Tags(<String>['linux'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/start_refusals.dart';
import 'package:porelo_mock/machine.dart';
import 'package:porelo_mock/mock_daemon.dart';

/// The holds on a host's unattended starts, as List and Watch answer them, and the person's Go on.
void main() {
  late MockDaemon daemon;
  late MockMachine machine;

  setUp(() async {
    daemon = MockDaemon();
    await daemon.start();
    machine = MockMachine(daemon, pace: Duration.zero);
    addTearDown(() async {
      await machine.close();
      await daemon.stop();
    });
  });

  Future<PoreloClient> connect() => PoreloClient.connect(Backend(socketPath: daemon.socketPath, label: 'mock'));

  // Harm: a host that never said it holds anything is shown as one that was restarted.
  test('a machine that answers no startsHeld says none was read', () async {
    final (_, holds) = await (await connect()).listing();
    expect(holds.holds, isNull);
    expect(holds.restartedAt, isNull);
  });

  // Harm: an empty list read as unsaid hides that nothing is held, or the reverse.
  test('an empty list is no hold, and a restart is read with its time and id', () async {
    machine.startsHeld = [];
    expect((await (await connect()).listing()).$2.holds, isEmpty);
    machine.restart(id: 'r-1', at: DateTime.utc(2026, 12, 7, 20, 39));
    final (_, holds) = await (await connect()).listing();
    expect(holds.restart?.id, 'r-1');
    expect(holds.restartedAt?.toUtc(), DateTime.utc(2026, 12, 7, 20, 39));
  });

  // Harm: a hold of a kind this build does not know is shown as none, and the host looks released.
  test('a hold of an unknown kind is kept with its word', () async {
    machine.hold('maintenance', 'm-1', by: 'someone');
    final (_, holds) = await (await connect()).listing();
    expect(holds.holds!.single.kind, 'maintenance');
    expect(holds.restart, isNull);
    expect(holds.otherKinds.single.by, 'someone');
  });

  // Harm: an entry that cannot be read drops out and the list reads shorter than it is.
  test('an entry without an id makes the whole list unsaid', () {
    final holds = HostHolds.from({
      'startsHeld': [
        {'kind': 'restart', 'id': 'r-1', 'since': '2026-12-07T20:39:00Z'},
        {'kind': 'restart'},
      ],
    });
    expect(holds.holds, isNull);
  });

  // Harm: a task a restart took reads as one running as before.
  test('a task says what became of it after a restart, with its reason', () async {
    machine.markAfterRestart('porelo-checkout-shell', 'NOT_BACK', why: 'its container is gone');
    machine.markAfterRestart('porelo-checkout-migrate', 'SOMETHING_NEW');
    final tasks = await (await connect()).tasks();
    final taken = tasks.firstWhere((each) => each.name == 'porelo-checkout-shell');
    expect(taken.afterRestart, AfterRestart.notBack);
    expect(taken.afterRestartWhy, 'its container is gone');
    final newer = tasks.firstWhere((each) => each.name == 'porelo-checkout-migrate');
    expect(newer.afterRestart?.word, 'SOMETHING_NEW');
    expect(newer.afterRestart?.isKnown, isFalse);
    expect(tasks.where((each) => each.afterRestart == null), isNotEmpty);
  });

  // Harm: a hold set or lifted is not pushed, so the window shows a host held after the person let it go.
  test('a watch pushes the hold when it is set and when it is lifted', () async {
    final seen = <HostHolds>[];
    final watching = (await connect()).watchListing().listen((each) => seen.add(each.$2));
    addTearDown(watching.cancel);
    await pumpEventQueue();
    machine.restart(id: 'r-1', at: DateTime.utc(2026, 12, 7, 20, 39));
    await pumpEventQueue();
    await (await connect()).liftStartsHold('restart', 'r-1');
    await pumpEventQueue();
    expect(seen.map((each) => each.restart?.id), [null, 'r-1', null]);
  });

  // Harm: a lift that names no id, or another, lets a newer restart go that the person never saw.
  test('a lift names the kind and the id it was given and answers the tasks put on the come-back list', () async {
    machine.restart(id: 'r-1', at: DateTime.utc(2026, 12, 7, 20, 39), interrupted: ['porelo-checkout-shell']);
    final listed = await (await connect()).liftStartsHold('restart', 'r-1');
    expect(machine.lifts, [('restart', 'r-1')]);
    expect(listed, ['porelo-checkout-shell']);
  });

  // Harm: a lift of a hold that no longer stands lets the person believe a newer restart is released.
  test('a lift of a hold that does not stand is refused as not held, and a newer hold stays', () async {
    machine.restart(id: 'r-2', at: DateTime.utc(2026, 12, 7, 21));
    await expectLater(
      (await connect()).liftStartsHold('restart', 'r-1'),
      throwsA(isA<LiftRefused>().having((refusal) => refusal.notHeld, 'notHeld', isTrue)),
    );
    expect((await (await connect()).listing()).$2.restart?.id, 'r-2');
  });

  // Harm: a hold no person lets go is lifted by a guess.
  test('a lift of a kind no person lets go is refused as such', () async {
    machine.hold('maintenance', 'm-1');
    await expectLater(
      (await connect()).liftStartsHold('maintenance', 'm-1'),
      throwsA(isA<LiftRefused>().having((refusal) => refusal.why, 'why', 'NotLiftable')),
    );
  });

  // Harm: a machine too old for the call is told as a refusal of the person's.
  test('a machine without the call is not supported, never refused', () async {
    daemon.remove('LiftStartsHold');
    await expectLater((await connect()).liftStartsHold('restart', 'r-1'), throwsA(isA<FeatureNotSupported>()));
  });

  // Harm: a person whose start was held is told only that it was refused, and does not know to let the host go on.
  test('a start refused as held says so in words, naming the host\'s page', () {
    final words = startRefusalWords(
      VarlinkException('org.fuin.porelo.Tasks1.StartsHeld', {
        'holds': [
          {'kind': 'restart', 'id': 'r-1', 'since': '2026-12-07T20:39:00Z'},
        ],
      }),
      machine: 'build-box',
    );
    expect(words, contains('build-box'));
    expect(words, contains('Go on'));
    expect(words, contains('page'));
  });
}
