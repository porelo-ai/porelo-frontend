import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/host_logins.dart';
import 'package:porelo_frontend/src/app/loopback_carrier.dart';
import 'package:porelo_frontend/src/app/ready_relays.dart';
import 'package:porelo_frontend/src/app/service_relays.dart';
import 'package:porelo_host/porelo_host.dart' show HostCardSsh;

const _key = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';

/// An ssh the test plays: it says and ends what the test tells it.
class _Ssh extends Fake implements Process {
  _Ssh([this.line = '']);

  final String line;
  final _out = StreamController<List<int>>();
  final _err = StreamController<List<int>>();
  final _exit = Completer<int>();
  bool killed = false;

  String get marker => RegExp('echo (porelo-[0-9a-f]{32});').firstMatch(line)![1]!;

  void says(String words) => _out.add(utf8.encode(words));
  void complains(String words) => _err.add(utf8.encode(words));
  void loggedIn() => says('$marker\n');

  void ends([int code = 0]) {
    if (_exit.isCompleted) return;
    unawaited(_out.close());
    unawaited(_err.close());
    _exit.complete(code);
  }

  @override
  final IOSink stdin = IOSink(StreamController<List<int>>()..stream.listen((_) {}));
  @override
  Stream<List<int>> get stdout => _out.stream;
  @override
  Stream<List<int>> get stderr => _err.stream;
  @override
  Future<int> get exitCode => _exit.future;
  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    killed = true;
    ends(-1);
    return true;
  }
}

/// A way whose relay comes when the test says, whether anybody still waits for it or not.
class _LateWay extends RelayWay {
  final starting = Completer<PlacedRelay>();

  @override
  Future<String> prove(BlockService service, Future<void> abandoned) async => '/run/user/1/a/b.sock';
  @override
  Future<bool> stillHolds(String path) async => true;
  @override
  Future<PlacedRelay> start(String path, Future<void> abandoned) => starting.future;
  @override
  Future<PlacedRelay> startReady(String path, Future<void> abandoned) => starting.future;
  @override
  String wordsOf(List<int> said) => '';
}

void main() {
  late List<_Ssh> started;
  setUp(() => started = []);

  Future<Process> start(String program, List<String> arguments) async {
    final ssh = _Ssh(arguments.last);
    started.add(ssh);
    return ssh;
  }

  List<String> command(String marker) => ['ssh', 'echo $marker; relay'];

  HostLogins loginsOf(CarrierBudget budget, [String host = 'box']) => HostLogins(host, host, budget, start: start);

  /// What [future] came to, once the test looks.
  List<Object?> outcome(Future<Object?> future) {
    final came = <Object?>[];
    future.then(came.add, onError: came.add);
    return came;
  }

  // Harm: sshd refuses logins once ten wait, so a page that asks a dozen things at once shows some as lost.
  test('a fifth login waits for the first four, whatever they are for, and one no longer wanted is dropped', () async {
    final budget = CarrierBudget();
    final logins = loginsOf(budget);
    // Another account of the same host counts with them.
    final other = HostLogins('other', 'bob@BOX', budget, start: start);
    // So does its card, whose name ssh is told instead.
    final card = HostCardSsh(
      name: 'alpha',
      address: 'box',
      sshPort: 22,
      hostKey: _key,
      login: 'alice',
      publicKey: _key,
    );
    final byCard = HostLogins('alpha', 'alpha', budget, card: card, start: start);
    outcome(logins.relay(command));
    outcome(other.relay(command));
    outcome(byCard.start(command));
    outcome(logins.ask(['ssh', 'id -u'], within: const Duration(seconds: 1)));
    await pumpEventQueue();
    expect(started, hasLength(4));
    final left = Completer<void>();
    final dropped = outcome(logins.relay(command, abandoned: left.future));
    final fifth = outcome(logins.relay(command));
    await pumpEventQueue();
    expect(started, hasLength(4));

    left.complete();
    await pumpEventQueue();
    expect(dropped.single, isA<Disconnected>());
    expect(started, hasLength(4), reason: 'nothing starts for one that left');

    // A relay that stays open holds no login's place.
    started.first.loggedIn();
    await pumpEventQueue();
    expect(started, hasLength(5));
    started.last.loggedIn();
    await pumpEventQueue();
    expect((fifth.single as WatchedRelay).reached, isTrue);
    for (final each in started) {
      each.ends();
    }
  });

  // Harm: a login that never ends holds its place for good, and after four of them nothing reaches the host.
  test('a login that takes too long is ended with what ssh said, and its place is free again', () {
    fakeAsync((clock) {
      final logins = loginsOf(CarrierBudget(loginsAtOnce: 1));
      final first = outcome(logins.relay(command));
      final second = outcome(logins.relay(command));
      clock.flushMicrotasks();
      started.single.complains('Still knocking');
      clock.elapse(const Duration(seconds: 11));
      expect((first.single as Disconnected).message, allOf(contains('in time'), contains('Still knocking')));
      expect(started.first.killed, isTrue);
      expect(started, hasLength(2));
      started.last.loggedIn();
      clock.flushMicrotasks();
      expect(second.single, isA<WatchedRelay>());
    });
  });

  // Harm: words a login profile prints are read as the service's answer, or the start of its answer is lost.
  test('what comes before the marker is dropped and what follows it is kept, however the bytes are cut', () async {
    final logins = loginsOf(CarrierBudget());
    final waits = logins.relay(command);
    await pumpEventQueue();
    final ssh = started.single..says('Welcome ${started.single.marker.substring(0, 20)}');
    ssh.says('no\nfrom the profile${ssh.marker.substring(0, 9)}');
    ssh.says('${ssh.marker.substring(9)}\nfirst');
    final relay = await waits;
    ssh.says(' and last');
    ssh.ends();
    expect(await utf8.decodeStream(relay.stdout), 'first and last');
  });

  // Harm: the start of the browser's page or of the daemon's answer is missing, since who asked listens from the start.
  test('one that is listened to before its marker loses nothing of its answer', () async {
    final logins = loginsOf(CarrierBudget());
    final relay = await logins.start(command);
    final ssh = started.single..says('noise${started.single.marker.substring(0, 9)}');
    await pumpEventQueue();
    final heard = outcome(utf8.decodeStream(relay.stdout));
    ssh.says('${ssh.marker.substring(9)}\nfirst');
    ssh.says(' and last');
    ssh.ends();
    await pumpEventQueue();
    expect(heard, ['first and last']);
  });

  // Harm: a short proof that went well reads as a host that cannot be reached, since its ssh was gone before its answer
  // was read.
  test('an ssh that exits before its answer was read still gives it', () async {
    final asked = outcome(loginsOf(CarrierBudget()).ask(['ssh', 'id -u'], within: const Duration(seconds: 5)));
    await pumpEventQueue();
    final ssh = started.single;
    ssh._exit.complete(0);
    await pumpEventQueue();
    ssh.says('${ssh.marker}\n1000\n');
    ssh.ends();
    unawaited(ssh._out.close());
    unawaited(ssh._err.close());
    await pumpEventQueue();
    expect(asked.single, isA<({int code, String out, String err})>().having((each) => each.out, 'out', '1000\n'));
  });

  // Harm: a request goes to a relay that ended just before, and its answer is waited for without end.
  test('one that ended before it was listened to ends its answer at once', () async {
    final ssh = _Ssh();
    final relay = WatchedRelay(ssh);
    ssh.ends();
    await pumpEventQueue();
    final read = outcome(relay.stdout.toList());
    await pumpEventQueue();
    expect(read, [isEmpty]);
  });

  // Harm: a login that prints without end fills the window's memory.
  test('a login that prints too much before its marker is refused', () async {
    final came = outcome(loginsOf(CarrierBudget()).relay(command));
    await pumpEventQueue();
    started.single.says('x' * (WatchedRelay.most + 1));
    await pumpEventQueue();
    expect((came.single as Disconnected).message, contains('64 KiB'));
    expect(started.single.killed, isTrue);
  });

  // Harm: an answer cut short is read as a service that is not there, or one that never ends holds the page.
  test('an answer of more bytes than may be, and one whose pipe stays open, are refused', () {
    fakeAsync((clock) {
      final logins = loginsOf(CarrierBudget());
      final long = outcome(logins.ask(['ssh', 'x'], within: const Duration(seconds: 5), most: 100));
      final open = outcome(logins.ask(['ssh', 'x'], within: const Duration(seconds: 5), most: 100));
      clock.flushMicrotasks();
      started[0]
        ..loggedIn()
        ..says('x' * 101);
      started[1].loggedIn();
      // Its process ended, a child of it keeps the pipe.
      started[1]._exit.complete(0);
      clock.flushMicrotasks();
      expect((long.single as Disconnected).message, contains('more than 100 bytes'));
      expect(open, isEmpty);
      clock.elapse(const Duration(seconds: 6));
      expect((open.single as Disconnected).reason, DisconnectionReason.timedOut);
      expect(started[0].killed, isTrue);
    });
  });

  group('the places of a host\'s services', () {
    // Harm: the streams of open pages take every place, and a press on the board waits without end.
    test('a call passes while the streams have taken all they may, and one more stream is told so', () async {
      final services = CarrierBudget().servicesOf('box');
      final places = [for (var i = 0; i < 12; i++) (await services.enter())!];
      expect(places.map((each) => each.staysOpen()), everyElement(isTrue));
      final thirteenth = (await services.enter())!;
      expect(thirteenth.staysOpen(), isFalse);
      thirteenth.leave();
      final calls = [for (var i = 0; i < 4; i++) (await services.enter())!];
      final waits = outcome(services.enter());
      await pumpEventQueue();
      expect(waits, isEmpty);
      calls.first.leave();
      await pumpEventQueue();
      expect(waits.single, isA<ServicePlace>());
      places.first.leave();
      expect((waits.single! as ServicePlace).staysOpen(), isTrue, reason: 'a stream that left makes room for one');
    });

    // Harm: the streams of several hosts and their daemons take every place there is, and each call waits without end.
    test('streams of every kind together leave a place of all for a call', () async {
      final budget = CarrierBudget(inAll: 4);
      final one = (await budget.servicesOf('one').enter())!;
      final two = (await budget.servicesOf('two').enter())!;
      expect([one.staysOpen(), two.staysOpen()], [true, true]);
      const stream = RelayUse.stream();
      expect(await budget.daemonOf('one').enter(stream), isNotNull);
      final waits = outcome(budget.daemonOf('two').enter(stream));
      await pumpEventQueue();
      expect(waits, isEmpty);
      final call = (await budget.servicesOf('three').enter().timeout(const Duration(seconds: 5)))!;
      expect(call.staysOpen(), isFalse);
      call.leave();
      expect(await budget.daemonOf('two').enter(const RelayUse.call()).timeout(const Duration(seconds: 5)), isNotNull);
      one.leave();
      await pumpEventQueue();
      expect(waits, hasLength(1), reason: 'a stream that left makes room for the next');
    });

    // Harm: relays nobody uses keep a request waiting, of this host, of a daemon or of the browser.
    test('one that waits ready gives its place to whoever asks', () async {
      final budget = CarrierBudget(perCard: 2, inAll: 5);
      final services = budget.servicesOf('box');
      final gave = <String>[];
      final used = services.spare(() => gave.add('used'))!..keep();
      services.spare(() => gave.add('first'));
      expect(services.spare(() {}), isNull, reason: 'the host has no more places');
      final asked = outcome(services.enter());
      await pumpEventQueue();
      expect(gave, ['first']);
      expect(asked, hasLength(1));

      final elsewhere = budget.servicesOf('other');
      elsewhere.spare(() => gave.add('second'));
      expect([budget.take(), budget.take()], [true, true]);
      expect(gave, ['first'], reason: 'there was room for them');
      expect(budget.take(), isTrue);
      expect(gave, ['first', 'second']);
      expect(budget.take(), isFalse);
      used.leave();
      expect(budget.take(), isTrue);
    });

    // Harm: a press waits behind the logins of relays nobody asked for.
    test('a login for one that is to wait ready is given up for one somebody waits for', () async {
      final logins = loginsOf(CarrierBudget(loginsAtOnce: 1));
      final spare = outcome(startReadyOver(logins, command, Completer<void>().future));
      await pumpEventQueue();
      expect(started, hasLength(1));
      outcome(logins.relay(command));
      await pumpEventQueue();
      expect(started.first.killed, isTrue);
      expect(started, hasLength(2));
      expect(spare.single, isA<Disconnected>());
      started.last.ends();
    });
  });

  // Harm: the page is closed while a relay is just starting, and its ssh stays behind for good.
  test('a relay that comes once its way was let go is ended, not handed out', () async {
    final way = _LateWay();
    final connection = RelayConnection('box', const BlockService(socket: 'a/b.sock'), way, ready: ValueNotifier(0));
    final opened = outcome(connection.open());
    await pumpEventQueue();
    connection.close();
    final ssh = _Ssh();
    way.starting.complete((relay: WatchedRelay(ssh), place: null));
    await pumpEventQueue();
    expect(ssh.killed, isTrue);
    expect(opened.single, isA<BlockConnectRefused>());
    expect(connection.isOver, isTrue);
  });

  group('relays that wait ready', () {
    late ValueNotifier<int> wanted;
    late List<WatchedRelay> made;
    late Object? refusal;
    setUp(() {
      wanted = ValueNotifier(2);
      made = [];
      refusal = null;
    });

    Future<PlacedRelay> ready(Future<void> abandoned) async {
      if (refusal case final why?) throw why;
      final ssh = _Ssh();
      started.add(ssh);
      final relay = WatchedRelay(ssh);
      made.add(relay);
      return (relay: relay, place: null);
    }

    int alive() => started.where((each) => !each.killed && !each._exit.isCompleted).length;

    // Harm: a request is written to a relay whose service has gone, and its answer never comes.
    test('one that ended is never handed out, and one that ends right after says so', () {
      fakeAsync((clock) {
        final pool = ReadyRelays(wanted)..hold(ready);
        clock.flushMicrotasks();
        started[0].ends();
        clock.flushMicrotasks();
        final taken = pool.take()!;
        expect(taken.relay, same(made[1]));
        started[1].ends();
        clock.flushMicrotasks();
        expect(taken.relay.over, isTrue);
        // Only its output ended: the service closed, and ssh has not exited yet.
        clock.elapse(const Duration(seconds: 2));
        final next = pool.take()!;
        expect(next.relay.over, isFalse);
        unawaited(started.last._out.close());
        clock.flushMicrotasks();
        expect(pool.take()?.relay, isNot(same(made.last)));
        pool.letGo();
      });
    });

    // Harm: the planner closes one that asked nothing after a minute, and the next press goes nowhere.
    test('one that was not used is replaced in time', () {
      fakeAsync((clock) {
        final pool = ReadyRelays(wanted, renewAfter: const Duration(seconds: 45))..hold(ready);
        clock.elapse(const Duration(seconds: 44));
        expect(started, hasLength(2));
        final used = pool.take()!;
        clock.elapse(const Duration(seconds: 2));
        expect(started[1].killed, isTrue);
        expect(used.relay.over, isFalse, reason: 'one in use is left alone');
        expect(alive(), 3);
        pool.letGo();
      });
    });

    // Harm: a change of the setting waits for a restart, or 0 still keeps programs on the host.
    test('as many wait as the setting says, at once', () {
      fakeAsync((clock) {
        final pool = ReadyRelays(wanted)..hold(ready);
        clock.flushMicrotasks();
        expect(alive(), 2);
        wanted.value = 4;
        clock.flushMicrotasks();
        expect(alive(), 4);
        wanted.value = 0;
        clock.flushMicrotasks();
        expect(alive(), 0);
        expect(pool.take(), isNull);
        wanted.value = 1;
        clock.flushMicrotasks();
        expect(alive(), 1);
        pool.letGo();
        expect(alive(), 0);
        wanted.value = 4;
        clock.elapse(const Duration(minutes: 5));
        expect(alive(), 0, reason: 'none is started once it was let go');
      });
    });

    // Harm: the person turns it down while the host is slow, and its logins go on all the same.
    test('a smaller number ends the logins still under way that are too many', () {
      fakeAsync((clock) {
        wanted.value = 4;
        final logins = loginsOf(CarrierBudget());
        final pool = ReadyRelays(wanted)..hold((abandoned) => startReadyOver(logins, command, abandoned));
        clock.flushMicrotasks();
        expect(alive(), 4);
        wanted.value = 1;
        clock.flushMicrotasks();
        expect(alive(), 1);
        wanted.value = 0;
        clock.flushMicrotasks();
        expect(alive(), 0);
        pool.letGo();
      });
    });

    // Harm: the window stands still for good once a host goes down under it.
    test('a start that refuses at once is asked again only after the pause', () {
      fakeAsync((clock) {
        var asked = 0;
        final pool = ReadyRelays(wanted)
          ..hold((abandoned) {
            // A loop without end is let out here, so this test fails instead of hanging.
            if (++asked > 50) return Completer<PlacedRelay>().future;
            throw const Disconnected('down');
          });
        expect(asked, 1);
        clock.elapse(const Duration(seconds: 1));
        expect(asked, 2);
        pool.letGo();
      });
    });

    // Harm: a host that refuses is logged in to in a loop, and locks the person out.
    test('a host that refuses is asked after pauses that grow', () {
      fakeAsync((clock) {
        final asked = <int>[];
        refusal = const Disconnected('no');
        wanted.value = 1;
        final pool = ReadyRelays(wanted)
          ..hold((abandoned) {
            asked.add(clock.elapsed.inSeconds);
            return ready(abandoned);
          });
        clock.elapse(const Duration(seconds: 31));
        expect(asked, [0, 1, 3, 7, 15, 31]);
        refusal = null;
        clock.elapse(const Duration(minutes: 1));
        expect(alive(), 1);
        pool.letGo();
      });
    });
  });
}
