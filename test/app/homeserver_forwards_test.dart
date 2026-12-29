import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/homeserver_forwards.dart';
import 'package:porelo_frontend/src/app/login_forward.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/tunnel.dart';
import 'package:porelo_host/porelo_host.dart' show HostCardSsh;

import '../features/support/world.dart';

class _Forward implements HeldForward {
  @override
  bool live = true;

  _Forward(this.closed);

  final void Function() closed;

  @override
  Future<void> close() async {
    live = false;
    closed();
  }
}

void main() {
  const vm = Machine(
    name: 'vm',
    socketPath: '/tmp/vm.sock',
    host: 'alice@vm',
    remoteSocket: '/run/user/1000/porelo/porelod.sock',
  );

  Future<Machines> machinesWithVm(Settings settings) async {
    final machines = Machines(settings, reach: (machine) => FakeBackend(const <Task>[]), tunnels: FakeTunnels());
    await machines.add(vm);
    return machines;
  }

  // Harm: every look at a card's homeserver, every 30 seconds, writes the settings file again though nothing changed.
  test("a card's repeated look writes nothing while its saved ports are unchanged", () async {
    final store = _CountingStore();
    final settings = Settings(store);
    addTearDown(settings.dispose);
    final card = Machine.fromHostCard(_card(), socketPath: '/tmp/alpha.sock');
    final tunnels = _UpTunnels(Tunnel(card, settings: settings)..state = TunnelState.up);
    addTearDown(tunnels.dispose);
    final forwards = HomeserverForwards(settings, tunnels: tunnels);
    addTearDown(forwards.dispose);
    await forwards.hold(card, 18082);
    expect(settings.homeservers.single, (machine: 'alpha', port: 18082, here: 18082));
    final written = store.writes;
    await forwards.hold(card, 18082);
    await forwards.hold(card, 18082);
    expect(store.writes, written);
    expect(forwards.portOf(card), 18082);
  });

  // Harm: a new local port is saved and then its address cannot be made, so the window keeps a port it never handed
  // to Element and the notice of the move is never shown.
  test('a card address that cannot be read is refused before the new port is saved', () async {
    final settings = Settings(MemorySettingsStore());
    addTearDown(settings.dispose);
    final card = Machine.fromHostCard(_UnreadableAddressCard(), socketPath: '/tmp/alpha.sock');
    await settings.rememberHomeserver('alpha', 18082, here: 19000);
    await expectLater(settings.homeserverPorts.keep(card, 18082, 19123), throwsA(isA<ForwardRefused>()));
    expect(settings.homeservers.single.here, 19000);
    expect(settings.homeserverPorts.moved, isEmpty);
  });

  // Harm: a client is sent to another program on the machine's usual port here.
  test('a busy remote port uses a free local port and keeps both ends', () async {
    final settings = Settings(MemorySettingsStore());
    final from = <(int, int)>[];
    final forwards = HomeserverForwards(
      settings,
      raise: (machine, port) async => throw PortInUse(machine, port),
      raiseFrom: (machine, port, here) async {
        from.add((port, here));
        return _Forward(() {});
      },
      freePort: () async => 18123,
      answers: (_) async => true,
    );
    addTearDown(forwards.dispose);
    await forwards.hold(vm, 8010);
    expect(from, [(8010, 18123)]);
    expect(forwards.portOf(vm), 18123);
    expect(settings.homeservers.single, (machine: 'vm', port: 8010, here: 18123));
    expect(forwards.refused, isEmpty);
    expect(forwards.moved, isEmpty, reason: 'the first choice replaces no saved address');
  });

  // Harm: restarting the window changes the address saved in the Matrix client.
  test('a restart reuses the saved local port before trying the remote port', () async {
    final store = MemorySettingsStore();
    final settings = Settings(store);
    final first = HomeserverForwards(
      settings,
      raise: (machine, port) async => throw PortInUse(machine, port),
      raiseFrom: (_, _, _) async => _Forward(() {}),
      freePort: () async => 18123,
    );
    await first.hold(vm, 8010);
    first.dispose();
    final again = Settings(store);
    await again.load();
    final raised = <int>[];
    final forwards = HomeserverForwards(
      again,
      raise: (_, _) async => throw StateError('the saved address must be tried first'),
      raiseFrom: (_, port, here) async {
        raised.add(here);
        return _Forward(() {});
      },
    );
    addTearDown(forwards.dispose);
    final machines = await machinesWithVm(again);
    addTearDown(machines.dispose);
    await forwards.restore(machines);
    expect(raised, [18123]);
    expect(forwards.portOf(vm), 18123);
    expect(forwards.moved, isEmpty);
  });

  // Harm: an old signed-in client loses its server without any explanation.
  test('a saved port now taken is replaced and said until seen', () async {
    for (final before in [8010, 18123]) {
      final settings = Settings(MemorySettingsStore());
      await settings.rememberHomeserver('vm', 8010, here: before);
      final machines = await machinesWithVm(settings);
      final forwards = HomeserverForwards(
        settings,
        raiseFrom: (machine, port, here) async {
          if (here == before) throw PortInUse(machine, here);
          return _Forward(() {});
        },
        freePort: () async => 19123,
        answers: (_) async => true,
      );
      await forwards.restore(machines);
      expect(forwards.portOf(vm), 19123);
      expect(forwards.moved.single.words, contains('http://127.0.0.1:19123'));
      expect(forwards.moved.single.words, contains('already signed in'));
      await forwards.retry(vm);
      expect(forwards.moved, hasLength(1));
      forwards.movedSeen('vm');
      expect(forwards.moved, isEmpty);
      forwards.dispose();
      machines.dispose();
    }
  });

  // Harm: a probe's port is taken between probing and binding, stopping an otherwise reachable chat.
  test('free-port bind races retry and stop with a refusal after bounded attempts', () async {
    for (final succeeds in [true, false]) {
      final settings = Settings(MemorySettingsStore());
      var attempts = 0;
      var candidate = 18122;
      final forwards = HomeserverForwards(
        settings,
        raise: (machine, port) async => throw PortInUse(machine, port),
        raiseFrom: (machine, port, here) async {
          attempts++;
          if (!succeeds || attempts == 1) throw PortInUse(machine, here);
          return _Forward(() {});
        },
        freePort: () async => ++candidate,
      );
      await forwards.hold(vm, 8010);
      if (succeeds) {
        expect(attempts, 2);
        expect(forwards.portOf(vm), 18124);
      } else {
        expect(attempts, inInclusiveRange(2, 10));
        expect(forwards.portOf(vm), isNull);
        expect(forwards.problemOf(vm), isNotEmpty);
        expect(settings.homeservers.single.here, isNull);
      }
      forwards.dispose();
    }
  });

  // Harm: another program taking a dead forward's port is trusted as the homeserver.
  test('a dropped forward is replaced even if another program answers its old port', () async {
    final settings = Settings(MemorySettingsStore());
    final dead = _LiveForward();
    var calls = 0;
    final probes = <int>[];
    final forwards = HomeserverForwards(
      settings,
      raise: (_, _) async => dead,
      raiseFrom: (machine, port, here) async {
        calls++;
        if (here == 8010) throw PortInUse(machine, here);
        return _LiveForward();
      },
      freePort: () async => 18123,
      answers: (port) async {
        probes.add(port);
        return true;
      },
    );
    addTearDown(forwards.dispose);
    await forwards.hold(vm, 8010);
    dead.live = false;
    expect(forwards.portOf(vm), isNull);
    await forwards.retry(vm);
    expect(calls, 2);
    expect(forwards.portOf(vm), 18123);
    expect(forwards.moved, hasLength(1));
    await forwards.retry(vm);
    expect(probes, [18123], reason: 'only the live local endpoint is probed');
  });

  // Harm: a local installation acquires a redundant forward and saved remote state.
  test('this computer raises and remembers no homeserver forward', () async {
    final settings = Settings(MemorySettingsStore());
    var raised = 0;
    final forwards = HomeserverForwards(
      settings,
      raise: (_, _) async {
        raised++;
        return _Forward(() {});
      },
    );
    addTearDown(forwards.dispose);
    await forwards.hold(Machine.local(), 18080);
    expect(raised, 0);
    expect(settings.homeservers, isEmpty);
  });

  // Harm: a client is handed an address the next window cannot restore after a settings write failed silently.
  test('a local address that was not saved is refused and its forward is closed', () async {
    final settings = Settings(_IgnoreLocalPortStore());
    var closed = 0;
    final forwards = HomeserverForwards(settings, raise: (_, _) async => _Forward(() => closed++));
    addTearDown(forwards.dispose);
    await forwards.hold(vm, 8010);
    expect(forwards.portOf(vm), isNull);
    expect(forwards.problemOf(vm), contains('saved'));
    expect(closed, 1);
  });

  // Harm: a homeserver that went with Porelo is asked for again and told as a fault while Porelo is taken off.
  test('a homeserver is not raised or told as refused while Porelo is taken off its machine', () async {
    final settings = Settings(MemorySettingsStore());
    await settings.rememberHomeserver('vm', 8010);
    final machines = await machinesWithVm(settings);
    addTearDown(machines.dispose);
    var tries = 0;
    final forwards = HomeserverForwards(
      settings,
      raise: (_, _) async {
        tries++;
        throw const ForwardRefused('it is gone');
      },
    );
    addTearDown(forwards.dispose);
    await forwards.restore(machines);
    expect((tries, forwards.refused.length), (1, 1));
    final done = Completer<void>();
    final running = machines.whileTakenOff([vm], () => done.future);
    await pumpEventQueue();
    await forwards.restore(machines);
    expect((tries, forwards.refused.length), (1, 0));
    done.complete();
    await running;
    await forwards.restore(machines);
    expect((tries, forwards.refused.length), (2, 1));
  });

  // Harm: a moved address stays attached to a disconnected or forgotten machine.
  test('letting a machine go clears its moved-address notice', () async {
    for (final forgets in [false, true]) {
      final settings = Settings(MemorySettingsStore());
      await settings.rememberHomeserver('vm', 8010, here: 18123);
      final machines = await machinesWithVm(settings);
      final forwards = HomeserverForwards(
        settings,
        raiseFrom: (machine, port, here) async {
          if (here == 18123) throw PortInUse(machine, here);
          return _Forward(() {});
        },
        freePort: () async => 19123,
      );
      await forwards.restore(machines);
      expect(forwards.moved, hasLength(1));
      forgets ? await machines.forget(vm) : await machines.disconnect(vm);
      expect(forwards.moved, isEmpty);
      expect(forwards.portOf(vm), isNull);
      forwards.dispose();
      machines.dispose();
    }
  });

  // Harm: a slow health check starts another ssh after the window has already closed.
  test('closing during a health check raises no replacement afterward', () async {
    final settings = Settings(MemorySettingsStore());
    final checked = Completer<bool>();
    var raised = 0;
    final forwards = HomeserverForwards(
      settings,
      raise: (_, _) async {
        raised++;
        return _Forward(() {});
      },
      answers: (_) => checked.future,
    );
    await forwards.hold(vm, 8010);
    final retrying = forwards.retry(vm);
    await pumpEventQueue();
    forwards.dispose();
    checked.complete(false);
    await retrying;
    expect(raised, 1);
  });

  // Walk 10: nheko lost its server when the Messages dialog closed. What was joined
  // before is reachable again when the window starts, at the same port.
  test('a homeserver joined before is forwarded again when the window starts, at the same port', () async {
    final settings = Settings(MemorySettingsStore());
    await settings.rememberHomeserver('vm', 8010);
    final raised = <int>[];
    final forwards = HomeserverForwards(
      settings,
      raise: (machine, port) async {
        raised.add(port);
        return _Forward(() {});
      },
      answers: (port) async => true,
    );
    addTearDown(forwards.dispose);
    final machines = await machinesWithVm(settings);
    addTearDown(machines.dispose);

    await forwards.restore(machines);

    expect(raised, <int>[8010]);
    expect(forwards.portOf(vm), 8010);
  });

  test('a forward that cannot be raised says why, and is kept to try again', () async {
    final settings = Settings(MemorySettingsStore());
    final forwards = HomeserverForwards(
      settings,
      raise: (machine, port) async => throw const ForwardRefused('Port 8010 is already in use on this computer.'),
      answers: (port) async => false,
    );
    addTearDown(forwards.dispose);

    await forwards.hold(vm, 8010);

    expect(forwards.portOf(vm), isNull);
    expect(forwards.problemOf(vm), contains('already in use'));
    expect(settings.homeservers.single.port, 8010);
  });

  test('one held forward for each machine: opening a chat again replaces what was kept, never doubles it', () async {
    final settings = Settings(MemorySettingsStore());
    final closed = <int>[];
    final forwards = HomeserverForwards(
      settings,
      raise: (machine, port) async => _Forward(() => closed.add(port)),
      answers: (port) async => false,
    );
    addTearDown(forwards.dispose);

    await forwards.hold(vm, 8010);
    await forwards.hold(vm, 8010);

    expect(settings.homeservers, hasLength(1));
    expect(closed, <int>[8010], reason: 'the first one, no longer answering, was let go before the second');
  });

  // The harm: an ssh forward that came up after the window closed its forwards was kept by nobody,
  // a process left holding a port.
  test('a forward that comes up after the forwards are closed is taken down at once', () async {
    final settings = Settings(MemorySettingsStore());
    final raising = Completer<HeldForward>();
    var closed = 0;
    final forwards = HomeserverForwards(
      settings,
      raise: (machine, port) => raising.future,
      answers: (port) async => true,
    );

    final held = forwards.hold(vm, 8010);
    await Future<void>.delayed(Duration.zero);
    forwards.dispose();
    raising.complete(_Forward(() => closed++));
    await held;

    expect(closed, 1);
  });

  // The harm: two raises for one port at once, the second failing on the port the first holds, and
  // its error said although the first forward is up.
  test('a homeserver asked for twice at once is raised once', () async {
    final settings = Settings(MemorySettingsStore());
    final raising = Completer<HeldForward>();
    var raised = 0;
    final forwards = HomeserverForwards(
      settings,
      raise: (machine, port) {
        raised++;
        return raising.future;
      },
      answers: (port) async => true,
    );
    addTearDown(forwards.dispose);

    final first = forwards.hold(vm, 8010);
    final second = forwards.retry(vm);
    await Future<void>.delayed(Duration.zero);
    raising.complete(_Forward(() {}));
    await Future.wait(<Future<void>>[first, second]);

    expect(raised, 1);
    expect(forwards.problemOf(vm), isNull);
  });

  // Harm: a port another machine's forward holds is taken for this one's, and a person signs in at the wrong server.
  test('a machine listed under the name of one that went is never served by its forward', () async {
    final settings = Settings(MemorySettingsStore());
    final raised = <(String, int)>[];
    final closed = <int>[];
    final forwards = HomeserverForwards(
      settings,
      raise: (machine, port) async {
        raised.add((machine.host, port));
        return _Forward(() => closed.add(port));
      },
      answers: (port) async => true,
    );
    addTearDown(forwards.dispose);
    const other = Machine(name: 'vm', socketPath: '/tmp/vm.sock', host: 'alice@other', remoteSocket: '/run/p.sock');
    await forwards.hold(vm, 8010);
    expect(forwards.portOf(other), isNull);
    await forwards.hold(other, 8010);
    expect(closed, [8010]);
    expect(raised, [('alice@vm', 8010), ('alice@other', 8010)]);
    expect(forwards.portOf(other), 8010);
  });

  // Harm: the window keeps reaching for a machine the person disconnected, or hands its port to the next of its name.
  test('a machine let go loses its forward at once and gets none again', () async {
    for (final forgets in [false, true]) {
      final settings = Settings(MemorySettingsStore());
      await settings.rememberHomeserver('vm', 8010);
      final raised = <int>[];
      var closed = 0;
      final forwards = HomeserverForwards(
        settings,
        raise: (_, port) async {
          raised.add(port);
          return _Forward(() => closed++);
        },
        answers: (_) async => true,
      );
      final machines = await machinesWithVm(settings);
      await forwards.restore(machines);
      expect(raised, [8010]);
      forgets ? await machines.forget(vm) : await machines.disconnect(vm);
      expect(closed, 1);
      await forwards.restore(machines);
      await forwards.hold(vm, 8010);
      expect(raised, [8010]);
      expect(settings.homeservers, forgets ? isEmpty : hasLength(1));
      forwards.dispose();
      machines.dispose();
    }
  });

  // Harm: the forward to a machine let go while it was raised stays up, and serves the next machine of its name.
  test('a machine let go or replaced while its forward is raised keeps none', () async {
    const other = Machine(name: 'vm', socketPath: '/tmp/other.sock', host: 'alice@other', remoteSocket: '/run/p.sock');
    for (final replaced in [false, true]) {
      final settings = Settings(MemorySettingsStore());
      final machines = await machinesWithVm(settings);
      final raising = Completer<HeldForward>();
      var closed = 0;
      final forwards = HomeserverForwards(settings, raise: (_, _) => raising.future, answers: (_) async => true);
      await forwards.restore(machines);
      final holding = forwards.hold(vm, 8010);
      await pumpEventQueue();
      replaced ? await machines.forget(vm) : await machines.disconnect(vm);
      if (replaced) await machines.add(other);
      raising.complete(_Forward(() => closed++));
      await holding;
      expect(closed, 1, reason: 'replaced: $replaced');
      expect(forwards.refused, isEmpty);
      if (replaced) expect(forwards.portOf(other), isNull);
      forwards.dispose();
      machines.dispose();
    }
  });

  // Harm: a window closed while it starts goes on raising forwards nobody takes down.
  test('a window closed while it raises the first forward raises no second', () async {
    final settings = Settings(MemorySettingsStore());
    await settings.rememberHomeserver('vm', 8010);
    const box = Machine(name: 'box', socketPath: '/tmp/box.sock', host: 'alice@box', remoteSocket: '/run/p.sock');
    await settings.rememberHomeserver('box', 8011);
    final machines = await machinesWithVm(settings);
    addTearDown(machines.dispose);
    await machines.add(box);
    final raising = Completer<HeldForward>();
    final raised = <int>[];
    final forwards = HomeserverForwards(
      settings,
      raise: (_, port) {
        raised.add(port);
        return raising.future;
      },
      answers: (_) async => true,
    );
    final restoring = forwards.restore(machines);
    await Future<void>.delayed(Duration.zero);
    forwards.dispose();
    raising.complete(_Forward(() {}));
    await restoring;
    expect(raised, [8010]);
  });

  // The harm: a forward whose far end resets the connection while it is tried, which the system
  // reports as an OSError rather than a SocketException, thrown out of the periodic look instead of
  // counting as a port that does not answer, so the forward is never raised again.
  test('a port whose connection is reset while it is tried does not answer', () async {
    final answered = await IOOverrides.runZoned(
      () => HomeserverForwards.answering(8010),
      socketConnect: (host, port, {sourceAddress, sourcePort = 0, timeout}) =>
          Future<Socket>.error(const OSError('Connection reset by peer', 104)),
    );

    expect(answered, isFalse);
  });
}

class _LiveForward implements HeldForward {
  @override
  bool live = true;

  @override
  Future<void> close() async {
    live = false;
  }
}

class _IgnoreLocalPortStore extends MemorySettingsStore {
  @override
  Future<void> write(Map<String, Object?> values) => super.write({...values, 'matrixLocalPorts': <String, int>{}});
}

const _key = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';

HostCardSsh _card() => HostCardSsh(
  name: 'alpha',
  address: 'alpha.example.org',
  sshPort: 22,
  hostKey: _key,
  login: 'alice',
  publicKey: _key,
  matrixPort: 18082,
);

/// A card whose homeserver address cannot be read, which a real card never gives: the refusal path alone.
class _UnreadableAddressCard extends HostCardSsh {
  _UnreadableAddressCard()
    : super(
        name: 'alpha',
        address: 'alpha.example.org',
        sshPort: 22,
        hostKey: _key,
        login: 'alice',
        publicKey: _key,
        matrixPort: 18082,
      );

  @override
  String? get matrixUrl => 'no address';
}

/// A store that counts its writes.
class _CountingStore extends MemorySettingsStore {
  int writes = 0;

  @override
  Future<void> write(Map<String, Object?> values) {
    writes++;
    return super.write(values);
  }
}

/// A card's tunnel that is up, raising nothing.
class _UpTunnels extends Tunnels {
  _UpTunnels(this.tunnel);

  final Tunnel tunnel;

  @override
  Tunnel? of(Machine machine) => tunnel;

  @override
  Future<bool> raiseFor(Machine machine, {bool onItsOwn = false}) async => true;
}
