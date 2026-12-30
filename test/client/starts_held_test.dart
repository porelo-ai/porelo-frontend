// Linux only: it stands the mock daemon on a unix socket.
@Tags(<String>['linux'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/common.dart' as contract;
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
    final (_, holds, _) = await (await connect()).listing();
    expect(holds.holds, isNull);
    expect(holds.restartedAt, isNull);
  });

  // Harm: an empty list read as unsaid hides that nothing is held, or the reverse.
  test('an empty list is no hold, and a restart is read with its time and id', () async {
    machine.startsHeld = [];
    expect((await (await connect()).listing()).$2.holds, isEmpty);
    machine.restart(id: 'r-1', at: DateTime.utc(2026, 12, 7, 20, 39));
    final (_, holds, _) = await (await connect()).listing();
    expect(holds.restart?.id, 'r-1');
    expect(holds.restartedAt?.toUtc(), DateTime.utc(2026, 12, 7, 20, 39));
  });

  // Harm: a hold of a kind this build does not know is shown as none, and the host looks released.
  test('a hold of an unknown kind is kept with its word', () async {
    machine.hold('maintenance', 'm-1', by: 'someone');
    final (_, holds, _) = await (await connect()).listing();
    expect(holds.holds!.single.kind, 'maintenance');
    expect(holds.restart, isNull);
    expect(holds.otherKinds.single.by, 'someone');
  });

  // Harm: an entry that cannot be read drops out and the list reads shorter than it is.
  test('an entry without an id makes the whole list unsaid', () {
    final holds = HostHolds.from(const [
      contract.StartsHold(kind: 'restart', id: 'r-1', since: '2026-12-07T20:39:00Z'),
      contract.StartsHold(kind: 'restart', id: '', since: ''),
    ], null);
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
    // Each step waits for the push before it, which comes over a real socket: a hold set before the watch's first
    // answer would already stand in it.
    await _until(() => seen.isNotEmpty);
    machine.restart(id: 'r-1', at: DateTime.utc(2026, 12, 7, 20, 39));
    await _until(() => seen.length == 2);
    await (await connect()).liftStartsHold('restart', 'r-1');
    await _until(() => seen.length == 3);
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
      DaemonRefusal('StartsHeld', {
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

  // Harm: the person's own unattended start held by their emergency stop is said as a restart, and they look for one.
  test('a start held by an emergency stop names the stop and Lift the stop, never a restart', () {
    final words = startRefusalWords(
      DaemonRefusal('StartsHeld', {
        'holds': [
          {'kind': 'emergency', 'id': 'e-1', 'since': '2026-12-10T18:00:00Z', 'by': 'person:cli'},
        ],
      }),
      machine: 'build-box',
    );
    expect(words, contains('emergency stop'));
    expect(words, contains('Lift the stop'));
    expect(words, contains("build-box's page"));
    expect(words, isNot(contains('restarted')));
  });

  // Harm: a start held by the host sends the person to a lift that does not exist.
  test('a start held by the host says only the host lifts it', () {
    final words = startRefusalWords(
      DaemonRefusal('StartsHeld', {
        'holds': [
          {
            'kind': 'host',
            'id': 'h-1',
            'since': '',
            'by': 'host:porelo-host',
            'reasons': ['down'],
          },
        ],
      }),
      machine: 'build-box',
    );
    expect(words, contains('only the host lifts it'));
    expect(words, isNot(contains('Lift the stop')));
    expect(words, isNot(contains('Go on')));
  });

  // Harm: one kind read drops the others, so a machine held twice looks held once.
  test('List names the kinds emergency, host and restart together, each with its fields', () async {
    machine.restart(id: 'r-1', at: DateTime.utc(2026, 12, 7, 20, 39));
    machine.hold('host', 'h-1', by: 'host:porelo-host');
    machine.startsHeld = [
      ...machine.startsHeld!.map(
        (each) => each.kind == 'host'
            ? contract.StartsHold(
                kind: each.kind,
                id: each.id,
                since: each.since,
                by: each.by,
                reasons: ['lock', 'down'],
              )
            : each,
      ),
    ];
    machine.holdForEmergency(by: 'person:cli');
    final (_, holds, _) = await (await connect()).listing();
    expect(holds.holds!.map((each) => each.kind), ['restart', 'host', 'emergency']);
    expect(holds.emergency?.by, 'person:cli');
    expect(holds.host?.reasons, ['lock', 'down']);
    expect(holds.restart?.id, 'r-1');
    expect(holds.otherKinds, isEmpty);
  });

  // Harm: a stop with nothing running is read as one that changed nothing, though it holds every unattended start.
  test("Panic's answer names the hold it set, and a preview sets none", () async {
    final client = await connect();
    final preview = await client.panic(dryRun: true);
    expect(preview.hold, isNull);
    expect(machine.startsHeld, isNull);
    final done = await client.panic();
    expect(done.hold?.kind, 'emergency');
    expect(done.hold?.by, 'person:socket');
    expect(done.holdFailed, isNull);
    final again = await client.panic();
    expect(again.hold?.id, done.hold?.id);
    expect((await client.listing()).$2.emergency?.id, done.hold?.id);
  });

  // Harm: a hold that could not be written is said as held, and the person relies on a stop that holds nothing back.
  test("Panic's answer says why the hold could not be written, and names none", () async {
    machine.emergencyHoldFails = 'the state directory is read-only';
    final done = await (await connect()).panic();
    expect(done.hold, isNull);
    expect(done.holdFailed, 'the state directory is read-only');
  });

  // Harm: lifting the stop's hold lifts the restart's too, or a host's hold is lifted by the person.
  test("a lift of the stop's hold ends it alone and lists nothing, and a host's is not liftable", () async {
    machine.restart(id: 'r-1', at: DateTime.utc(2026, 12, 7, 20, 39), interrupted: ['porelo-checkout-shell']);
    machine.hold('host', 'h-1', by: 'host:porelo-host');
    final stop = machine.holdForEmergency();
    final client = await connect();
    expect(await client.liftStartsHold('emergency', stop.id), isEmpty);
    final (_, holds, _) = await client.listing();
    expect(holds.emergency, isNull);
    expect(holds.restart?.id, 'r-1');
    await expectLater(
      client.liftStartsHold('host', 'h-1'),
      throwsA(isA<LiftRefused>().having((refusal) => refusal.why, 'why', 'NotLiftable')),
    );
    expect((await client.listing()).$2.host?.id, 'h-1');
  });
}

/// Waits up to five seconds for [done]; the expectation after it says what did not come.
Future<void> _until(bool Function() done) async {
  for (var i = 0; i < 500 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}
