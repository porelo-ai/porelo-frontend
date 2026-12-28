import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/loopback_carrier.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/tunnel.dart';
import 'package:porelo_frontend/src/app/windows_vault_unlock.dart';
import 'package:porelo_host/porelo_host.dart';

import '../support/noted_host_key.dart';

const publicKey = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';

/// What the daemon's relay stand-in does when it is asked.
enum _Says { answer, foreign, bannerOnly, malformed, denied, otherKey, page, broken, bare, refused, later }

/// A host's card connected from a Windows desktop, with the ssh stand-in: Windows' OpenSSH holds no master and its
/// `-L` port can never be proven its own, so the window holds each card port itself and carries every connection over
/// an ssh of its own; the daemon goes through the relay, and its answer alone makes the card up.
/// What the account's login profile prints.
const _profile = 'Welcome to the host\n';

/// The host the card names, as its logins are counted.
const _host = 'alpha.example.org:2222';

void main() {
  final families = [InternetAddress.loopbackIPv4, InternetAddress.loopbackIPv6];
  late Desk before;
  late Directory folder;
  late Map<String, String> environment;
  late Machine host;
  late List<int> ports;
  late List<List<String>> launches;
  late List<String> carried;
  late List<_Relay> carryingChildren;
  int? carryExit;
  late List<_Relay> relays;
  late _Unlock unlock;
  late _Files files;
  late _Says says;

  /// The test's ports, bound on both families from the moment they are picked until the card takes them over: a port
  /// let go between picking and the card's bind could be taken by a test running beside this one, and the card would
  /// then be refused for a reason of this machine's, not its own.
  late Map<(String, int), RawServerSocket> reserved;

  Future<int> freePort() async {
    // A port whose other family is taken is picked again; a machine that refuses every one fails here, never hangs.
    for (var attempt = 1; ; attempt++) {
      final four = await LoopbackCarrier.bindExclusive(InternetAddress.loopbackIPv4, 0);
      final port = four.port;
      try {
        final six = await LoopbackCarrier.bindExclusive(InternetAddress.loopbackIPv6, port);
        reserved[(InternetAddress.loopbackIPv4.address, port)] = four;
        reserved[(InternetAddress.loopbackIPv6.address, port)] = six;
        return port;
      } on SocketException catch (refused) {
        await four.close();
        if (attempt >= 20) fail('no port free on both loopback families: $refused');
      }
    }
  }

  /// Hands the card a port the test holds for it, or binds one it does not hold as the window does.
  Future<RawServerSocket> takeReserved(InternetAddress address, int port) async =>
      reserved.remove((address.address, port)) ?? await LoopbackCarrier.bindExclusive(address, port);

  /// Lets go of the test's hold on [port] for [address] alone, so another program may take it.
  Future<void> unreserve(InternetAddress address, int port) async => reserved.remove((address.address, port))?.close();

  Future<bool> bindable(InternetAddress address, int port) async {
    try {
      final socket = await ServerSocket.bind(address, port, v6Only: address.type == InternetAddressType.IPv6);
      await socket.close();
      return true;
    } on SocketException {
      return false;
    }
  }

  Future<void> until(bool Function() condition) async {
    for (var turn = 0; turn < 200 && !condition(); turn++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  /// Whether a connection to [port] on [address] is closed by the window within a moment.
  Future<bool> closedAtOnce(InternetAddress address, int port) async {
    final Socket client;
    try {
      client = await Socket.connect(address, port);
    } on SocketException {
      return false;
    }
    try {
      await client.drain<void>().timeout(const Duration(seconds: 2));
      return true;
    } on TimeoutException {
      return false;
    } on SocketException {
      return true;
    } finally {
      client.destroy();
    }
  }

  Tunnels tunnelsWith({
    Settings? settings,
    Future<int> Function()? freeMatrixPort,
    Duration appears = const Duration(seconds: 5),
    CarrierBudget? budget,
    BindLoopback? bind,
    HostUnlocker? unlocker,
  }) {
    final tunnels = Tunnels(
      settings: settings,
      freeMatrixPort: freeMatrixPort,
      carrierBudget: budget,
      carrierBind: bind ?? takeReserved,
      configEnvironment: environment,
      appears: appears,
      start: (asked) async {
        // The far shell's part of the command: the line that says the login is done.
        final marked = RegExp('echo (porelo-[0-9a-f]{32}); ').firstMatch(asked.last)!;
        final command = [...asked.take(asked.length - 1), asked.last.replaceFirst(marked[0]!, '')];
        // Harm: what the account's login profile prints is taken for the daemon's answer, or is sent to the browser.
        final marker = '${marked[1]}\n';
        final first = marked.start == 0 ? '$marker$_profile' : '$_profile$marker';
        launches.add(command);
        final line = command.last;
        if (line.contains('porelo daemon connect')) {
          final relay = _Relay(says, first);
          relays.add(relay);
          return relay;
        }
        carried.add(line);
        final child = _Relay(_Says.later, first);
        carryingChildren.add(child);
        if (carryExit case final code?) Timer.run(() => child._finish(code));
        return child;
      },
      run: (command) async => ProcessResult(0, 0, '', ''),
      keyAvailable: (_) async => true,
      portsAvailable: (_) async {},
      unlocker: unlocker ?? unlock,
      writer: files,
    );
    addTearDown(() async {
      await tunnels.dropEverything();
      tunnels.dispose();
    });
    return tunnels;
  }

  setUp(() async {
    before = desk;
    // Windows' temporary folder may be named by its short form (C:\Users\RUNNER~1\...), which an SSH path refuses for
    // its ~: there the test's folder lies in the checkout's own tool folder, named in full.
    // The temporary folder of macOS lies behind a link, which an SSH path refuses too: there it is named as it is.
    final temporary = Platform.isWindows
        ? Directory('.dart_tool').absolute
        : Directory(Directory.systemTemp.resolveSymbolicLinksSync());
    folder = temporary.createTempSync('w-');
    // An APPDATA Windows' path rules and this test's file system both take: the stand-in writer keeps the files.
    environment = {'SystemRoot': r'C:\Windows', 'APPDATA': folder.path};
    desk = Desk.of('windows', environment);
    reserved = {};
    addTearDown(() async {
      for (final socket in reserved.values) {
        await socket.close();
      }
    });
    ports = [await freePort(), await freePort(), await freePort()];
    final card = HostCardSsh(
      name: 'alpha',
      address: 'alpha.example.org',
      sshPort: 2222,
      hostKey: publicKey,
      login: 'alice',
      publicKey: publicKey,
      webPort: ports[0],
      gitPort: ports[1],
      matrixPort: ports[2],
    );
    host = Machine.fromHostCard(card, socketPath: '');
    launches = [];
    carried = [];
    carryingChildren = [];
    carryExit = null;
    relays = [];
    unlock = _Unlock();
    files = _Files();
    says = _Says.answer;
    addTearDown(() {
      desk = before;
      folder.deleteSync(recursive: true);
    });
  });

  // Harm: Windows refuses the host for its Matrix port instead of carrying the homeserver on a kept local one.
  test('a busy Matrix port is relocated by the Windows carrier and keeps its remote role', () async {
    await unreserve(InternetAddress.loopbackIPv4, ports[2]);
    final occupied = await ServerSocket.bind(InternetAddress.loopbackIPv4, ports[2]);
    addTearDown(occupied.close);
    final settings = Settings(MemorySettingsStore());
    // The replacement comes from the test's own held ports, so no test running beside it can take it first.
    final tunnels = tunnelsWith(settings: settings, freeMatrixPort: freePort);
    expect(await tunnels.raiseFor(host), isTrue, reason: tunnels.of(host)?.problem);
    final here = tunnels.of(host)!.matrixHere!;
    expect(here, isNot(ports[2]));
    expect(settings.homeservers.single.here, here);
    final client = await Socket.connect(InternetAddress.loopbackIPv4, here);
    addTearDown(client.destroy);
    await until(() => carried.isNotEmpty);
    expect(carried.last, contains('porelo service connect homeserver'));
    expect(host.hostCard!.matrixPort, ports[2]);
    for (final port in [ports[0], ports[1]]) {
      expect(await bindable(InternetAddress.loopbackIPv4, port), isFalse);
    }
  });

  // Harm: an ssh -L port on Windows is bound with SO_REUSEADDR after ssh says it listens, so another program takes or
  // shares it and receives the person's sign-ins; or the card asks Windows' OpenSSH for a master it cannot hold.
  test('no ssh is started with -L, -R or a master, and the window holds both families of each port', () async {
    final tunnels = tunnelsWith();

    expect(await tunnels.raiseFor(host), isTrue, reason: '${tunnels.of(host)?.problem}');

    final config = '${folder.path}\\porelo\\ssh\\alpha.conf';
    expect(host.sshConfig, config);
    for (final command in launches) {
      expect(command, isNot(anyOf(contains('-L'), contains('-R'), contains('-M'), contains('-N'))));
    }
    expect(launches.single, containsAllInOrder(['-F', config, '-T', 'alpha']), reason: 'only the relay ran');
    expect(reserved, isEmpty, reason: 'every port is the card\'s own now, none still the test\'s');
    for (final port in ports) {
      for (final family in families) {
        expect(await bindable(family, port), isFalse, reason: '${family.address}:$port is held');
      }
    }
    expect(unlock.calls, [('alpha', config)], reason: "Core's unlock goes as a process of its own");
    expect(files.written[config], isNot(contains('Control')));
  });

  // Harm: a connection meant for one service reaches another's socket, or a path a caller chose.
  test('a connection to each port is carried over its own ssh to its own role', () async {
    final tunnels = tunnelsWith();
    expect(await tunnels.raiseFor(host), isTrue, reason: '${tunnels.of(host)?.problem}');

    for (final (index, family) in [
      (0, InternetAddress.loopbackIPv4),
      (1, InternetAddress.loopbackIPv6),
      (2, InternetAddress.loopbackIPv4),
    ]) {
      final client = await Socket.connect(family, ports[index]);
      addTearDown(client.destroy);
      await until(() => carried.length == index + 1);
    }

    expect(carried, [
      for (final role in ['forge-web', 'forge-git', 'homeserver']) inTheLoginShell('porelo service connect $role'),
    ]);
    final carrying = launches.where((command) => carried.contains(command.last)).toList();
    expect(carrying.first.take(6), [
      windowsOpenSsh('ssh'),
      '-F',
      '${folder.path}\\porelo\\ssh\\alpha.conf',
      '-T',
      '--',
      'alpha',
    ]);
  });

  // Harm: the browser's connections and the question to the daemon come on top of the page's logins, and the host's sshd
  // refuses some of them.
  test('the question to the daemon and each carried connection wait for a login\'s place', () async {
    final budget = CarrierBudget(loginsAtOnce: 1);
    final tunnels = tunnelsWith(budget: budget);
    var held = (await budget.loginsOf(_host).enter())!;
    final raising = tunnels.raiseFor(host);
    await until(() => reserved.isEmpty);
    await pumpEventQueue();
    expect(launches, isEmpty);
    held.leave();
    expect(await raising, isTrue, reason: '${tunnels.of(host)?.problem}');

    held = (await budget.loginsOf(_host).enter())!;
    final client = await Socket.connect(InternetAddress.loopbackIPv4, ports[0]);
    addTearDown(client.destroy);
    await pumpEventQueue();
    expect(carried, isEmpty);
    held.leave();
    await until(() => carried.isNotEmpty);
    expect(carried, hasLength(1));
  });

  // Harm: the person disconnects a slow host, and the logins that still waited go there afterwards all the same.
  test('a machine let go takes the logins its question and its connections wait for along', () async {
    final budget = CarrierBudget(loginsAtOnce: 1);
    final tunnels = tunnelsWith(budget: budget);
    var held = (await budget.loginsOf(_host).enter())!;
    addTearDown(() => held.leave());
    final raising = tunnels.raiseFor(host);
    await until(() => reserved.isEmpty);
    await pumpEventQueue();
    await tunnels.dropEverything().timeout(const Duration(seconds: 5));
    expect(await raising.timeout(const Duration(seconds: 5)), isFalse);
    held.leave();
    await pumpEventQueue();
    expect(launches, isEmpty);

    final again = tunnelsWith(budget: budget);
    expect(await again.raiseFor(host), isTrue, reason: '${again.of(host)?.problem}');
    held = (await budget.loginsOf(_host).enter())!;
    final client = await Socket.connect(InternetAddress.loopbackIPv4, ports[0]);
    addTearDown(client.destroy);
    await pumpEventQueue();
    await again.dropEverything().timeout(const Duration(seconds: 5));
    held.leave();
    await pumpEventQueue();
    expect(carried, isEmpty);
  });

  // Harm: the card is shown reached, its vault unlocked and its ports carried on the word of ssh or of whatever
  // answers, not on the daemon's own answer through the relay.
  for (final (name, saying) in [
    ('a banner on stderr alone', _Says.bannerOnly),
    ('malformed output', _Says.malformed),
    ('failed authentication', _Says.denied),
    ('an answer of no Porelo daemon', _Says.foreign),
    ('a page of another program', _Says.page),
    ('an answer that stops before its end', _Says.broken),
    ('an answer that only names the contract', _Says.bare),
    ('a refusal', _Says.refused),
  ]) {
    test('$name leaves the card down, its ports held and carrying nothing', () async {
      says = saying;
      final tunnels = tunnelsWith(appears: const Duration(milliseconds: 300));

      expect(await tunnels.raiseFor(host), isFalse);

      expect(tunnels.of(host)?.state, TunnelState.down);
      expect(unlock.calls, isEmpty);
      expect(await closedAtOnce(InternetAddress.loopbackIPv4, ports[0]), isTrue);
      expect(carried, isEmpty);
      expect(reserved, isEmpty, reason: 'every port is the card\'s own now, none still the test\'s');
      expect(await bindable(InternetAddress.loopbackIPv6, ports[2]), isFalse, reason: 'the ports stay held');
    });
  }

  // Harm: on Windows the window knocks on and on at a server that may be somebody else's.
  test('another host key is told apart from a refused login', () async {
    final tunnels = tunnelsWith(appears: const Duration(milliseconds: 300));
    for (final (saying, another) in [(_Says.otherKey, true), (_Says.denied, false)]) {
      says = saying;
      expect(await tunnels.raiseFor(host), isFalse);
      expect(tunnels.of(host)?.anotherHostKey, another);
      expect(tunnels.of(host)?.turnedAway, !another);
      expect(tunnels.of(host)?.notNow?.anotherKey ?? false, another);
    }
  });

  // Harm: an answer to a card the person already let go makes it up again, with its vault unlocked.
  test('an answer that arrives after the card was released sets nothing', () async {
    says = _Says.later;
    final tunnels = tunnelsWith();
    final raising = tunnels.raiseFor(host);
    await until(() => relays.isNotEmpty);

    // The window ends: what is raising is interrupted, and the daemon's answer comes only then.
    final dropping = tunnels.dropEverything();
    relays.single.answer();
    await dropping;

    expect(await raising, isFalse);
    expect(tunnels.of(host)?.state, isNot(TunnelState.up));
    expect(unlock.calls, isEmpty);
    for (final family in families) {
      expect(await bindable(family, ports[0]), isTrue, reason: 'a released card holds nothing');
    }
  });

  // Harm: while a card reconnects, its ports are free a moment and another program takes them.
  test('the ports stay held on both families through a reconnect, closing what comes meanwhile', () async {
    final tunnels = tunnelsWith(appears: const Duration(milliseconds: 300));
    expect(await tunnels.raiseFor(host), isTrue, reason: '${tunnels.of(host)?.problem}');

    says = _Says.bannerOnly;
    await tunnels.raiseAgainIfItDropped(host);
    expect(tunnels.of(host)?.state, TunnelState.down, reason: 'the reconnect asked the daemon again');
    for (final family in families) {
      expect(await bindable(family, ports[1]), isFalse);
    }
    expect(await closedAtOnce(InternetAddress.loopbackIPv6, ports[1]), isTrue);
    expect(carried, isEmpty);

    says = _Says.answer;
    await tunnels.raiseAgainIfItDropped(host);
    expect(tunnels.of(host)?.state, TunnelState.up);
    final client = await Socket.connect(InternetAddress.loopbackIPv6, ports[1]);
    addTearDown(client.destroy);
    await until(() => carried.isNotEmpty);
    expect(carried, [inTheLoginShell('porelo service connect forge-git')]);
  });

  // Harm: a connection carried before a reconnect keeps reaching the host while the card is not up, or one accepted
  // while it raises again is carried before the daemon answered.
  test('a reconnect closes what it carried and carries nothing until the daemon answers again', () async {
    final tunnels = tunnelsWith(appears: const Duration(milliseconds: 500));
    expect(await tunnels.raiseFor(host), isTrue, reason: '${tunnels.of(host)?.problem}');
    final before = await Socket.connect(InternetAddress.loopbackIPv4, ports[0]);
    addTearDown(before.destroy);
    await until(() => carried.isNotEmpty);
    final closing = before.drain<void>().then((_) => true, onError: (Object _) => true);

    says = _Says.later;
    final again = tunnels.raiseAgainIfItDropped(host);
    await until(() => relays.length == 2);
    final closedWhileRaising = await closing.timeout(const Duration(seconds: 2), onTimeout: () => false);
    final newcomerClosed = await closedAtOnce(InternetAddress.loopbackIPv4, ports[0]);
    await again;

    expect(closedWhileRaising, isTrue, reason: 'the connection carried before is closed');
    expect(newcomerClosed, isTrue, reason: 'nothing is carried while it raises');
    expect(carried, hasLength(1));
    expect(carryingChildren.single.killed, isTrue, reason: 'its ssh is ended');
  });

  // Harm: a listener the system closed leaves its port to whatever program binds it next, while the card stays up and
  // its forge's address goes to that program.
  test('a port the system let go takes the card down, naming it, and Connect holds every port anew', () async {
    final listeners = <_Failing>[];
    final tunnels = tunnelsWith(
      bind: (address, port) async {
        final listener = _Failing(address, port);
        listeners.add(listener);
        return listener;
      },
    );
    expect(await tunnels.raiseFor(host), isTrue, reason: '${tunnels.of(host)?.problem}');
    final held = listeners.length;

    listeners.first.events.addError(const SocketException('accept failed'));
    await until(() => tunnels.of(host)?.state == TunnelState.down);

    expect(tunnels.of(host)?.state, TunnelState.down);
    expect(tunnels.of(host)?.problem, contains('${ports[0]}'));
    expect(await tunnels.raiseFor(host), isTrue, reason: '${tunnels.of(host)?.problem}');
    expect(listeners, hasLength(held * 2), reason: 'every port is bound again');
  });

  // Harm: connecting many cards at once starts an ssh for each, with the person's key, beyond the window's cap.
  test("the daemon's probes of many cards stay within the cap of all", () async {
    final cards = [
      for (final name in ['alpha', 'beta', 'gamma'])
        Machine.fromHostCard(
          HostCardSsh.fromStored({
            ...host.hostCard!.stored,
            'name': name,
            'services': {'forge': null, 'matrix': null},
          }),
          socketPath: '',
        ),
    ];
    says = _Says.later;
    final tunnels = tunnelsWith(appears: const Duration(milliseconds: 500), budget: CarrierBudget(inAll: 2));

    final raising = [for (final card in cards) tunnels.raiseFor(card)];
    await until(() => relays.length >= 2);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    final probing = relays.length;
    await Future.wait(raising);

    expect(probing, 2);
    expect(cards.where((card) => tunnels.of(card)?.problem?.contains('connections') ?? false), hasLength(1));
  });

  // Harm: a forge or homeserver page that never loads or stops halfway is not explained, so the person cannot tell a
  // host whose porelo does not know the service from one that serves none or is down, or from one that broke off.
  for (final (code, said) in [(64, 'older than'), (69, 'serves no '), (70, 'broke off')]) {
    test('a carried connection whose host relay exits $code says what it means: $said', () async {
      final tunnels = tunnelsWith();
      expect(await tunnels.raiseFor(host), isTrue, reason: '${tunnels.of(host)?.problem}');
      carryExit = code;

      final client = await Socket.connect(InternetAddress.loopbackIPv4, ports[1]);
      addTearDown(client.destroy);
      await until(() => tunnels.of(host)?.words != null);

      expect(tunnels.of(host)?.words, allOf(contains(said), contains('Git')));
      expect(tunnels.of(host)?.state, TunnelState.up, reason: 'the daemon still answers');
    });
  }

  // Harm: every page closed by the browser itself is said on the card as a fault of the host.
  test('a carried connection whose relay ends well says nothing', () async {
    final tunnels = tunnelsWith();
    expect(await tunnels.raiseFor(host), isTrue, reason: '${tunnels.of(host)?.problem}');
    carryExit = 0;

    final client = await Socket.connect(InternetAddress.loopbackIPv4, ports[1]);
    addTearDown(client.destroy);
    await until(() => carried.isNotEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 200));

    expect(tunnels.of(host)?.words, isNull);
  });

  // Harm: Connect goes on beside another program holding one of the card's ports, which then receives what is meant for
  // the card.
  test('a port another program holds refuses Connect, naming it, and holds no other', () async {
    await unreserve(InternetAddress.loopbackIPv6, ports[1]);
    final squatter = await ServerSocket.bind(InternetAddress.loopbackIPv6, ports[1], v6Only: true);
    addTearDown(squatter.close);
    final tunnels = tunnelsWith();

    expect(await tunnels.raiseFor(host), isFalse);

    expect(tunnels.of(host)?.problem, contains('${ports[1]}'));
    expect(relays, isEmpty, reason: 'nothing is asked of the host');
    for (final family in families) {
      expect(await bindable(family, ports[0]), isTrue);
    }
  });

  // Harm: a card with no forge and no homeserver is counted up without anything having answered.
  test("a host forwarding no port is up only on its daemon's answer", () async {
    host = Machine.fromHostCard(
      HostCardSsh.fromStored({
        ...host.hostCard!.stored,
        'services': {'forge': null, 'matrix': null},
      }),
      socketPath: '',
    );
    says = _Says.bannerOnly;
    final silent = tunnelsWith(appears: const Duration(milliseconds: 300));
    expect(await silent.raiseFor(host), isFalse);
    expect(unlock.calls, isEmpty);

    says = _Says.answer;
    final answering = tunnelsWith();
    expect(await answering.raiseFor(host), isTrue, reason: '${answering.of(host)?.problem}');
    expect(unlock.calls, hasLength(1));
  });

  // Harm: the look at the host key waits for the daemon's answer again, or the vault is opened without that answer.
  for (final answers in [true, false]) {
    test(
      'the host key is looked at while the daemon is asked, and the vault ${answers ? 'after it' : 'not at all '
                'where it refuses'}',
      () async {
        says = _Says.later;
        final asked = <String>[];
        final tunnels = tunnelsWith(
          unlocker: WindowsHostUnlocker(
            start: (command) async {
              asked.add(command.last);
              if (command.last == 'exit') noteTheKey(command, '[alpha.example.org]:2222 $publicKey');
              return _Ended();
            },
            agent: _NoKeys(() => asked.add('agent')),
            environment: environment,
            windows: true,
          ),
        );
        final raising = tunnels.raiseFor(host);
        await until(() => relays.isNotEmpty && asked.isNotEmpty);
        await pumpEventQueue();
        expect(asked, ['exit'], reason: 'the daemon has not answered yet');

        if (answers) {
          relays.single.answer();
        } else {
          relays.single._finish(1);
        }

        expect(await raising, answers);
        expect(asked, answers ? ['exit', 'agent'] : ['exit']);
      },
    );
  }
}

/// An agent that holds no key, and says that it was asked.
class _NoKeys implements SshAgent {
  _NoKeys(this._asked);

  final void Function() _asked;

  @override
  Future<List<Uint8List>> keys() async {
    _asked();
    return const [];
  }

  @override
  Future<Uint8List> sign(Uint8List key, Uint8List data) => throw StateError('no key is held');
}

/// The ssh that looks at the host key: it ends without a login.
class _Ended extends Fake implements Process {
  @override
  Stream<List<int>> get stdout => const Stream.empty();
  @override
  Stream<List<int>> get stderr => const Stream.empty();
  @override
  final IOSink stdin = IOSink(StreamController<List<int>>()..stream.drain<void>());
  @override
  Future<int> get exitCode async => 255;
  @override
  int get pid => 1;
  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) => true;
}

class _Unlock implements HostUnlocker {
  final calls = <(String, String)>[];
  @override
  Future<HostUnlockResult> unlock(HostCardSsh card, String config) async {
    calls.add((card.name, config));
    return const HostUnlockResult(HostUnlockState.unlocked);
  }

  @override
  Future<void> cancel(String host) async {}
}

/// Keeps what would be published, by path, and protects nothing: Windows' ACLs are not this test's.
class _Files extends HostFileWriter {
  final written = <String, String>{};

  @override
  Future<void> protectDirectory(Directory directory) async {}

  @override
  Future<bool> check(File file, List<int> bytes) async => false;

  @override
  Future<void> write(File file, List<int> bytes) async => written[file.path] = utf8.decode(bytes);
}

/// The ssh stand-in: as the daemon's relay it answers Info as it is told; as a carried connection's ssh, or told
/// to wait, it says nothing until it is killed.
class _Relay extends Fake implements Process {
  _Relay(this.says, String first) {
    if (says != _Says.denied && says != _Says.otherKey) _out.add(utf8.encode(first));
    if (says == _Says.bannerOnly) _errors.add(utf8.encode('Welcome to alpha. Authorized use only.\n'));
    if (says == _Says.denied) {
      _errors.add(utf8.encode('alice@alpha.example.org: Permission denied (publickey).\n'));
      _finish(255);
    }
    if (says == _Says.otherKey) {
      _errors.add(utf8.encode('Host key verification failed.\n'));
      _finish(255);
    }
  }

  final _Says says;
  final _out = StreamController<List<int>>();
  final _errors = StreamController<List<int>>();
  final _exit = Completer<int>();
  late final _In _in = _In(this);
  bool killed = false;

  void _asked() {
    switch (says) {
      case _Says.answer:
        answer();
      case _Says.foreign:
        _reply(_info(['Other']));
      case _Says.malformed:
        _out.add(utf8.encode('Last login: yesterday\r\n\r\n'));
      case _Says.page:
        _reply(const {}, type: 'text/html');
      case _Says.broken:
        _reply(_info(['TaskControl']), short: 1);
      case _Says.bare:
        _reply({
          'contracts': [
            {'contract': 'TaskControl', 'version': '1.0'},
          ],
        });
      case _Says.refused:
        _reply({'error': 'MethodNotFound', 'parameters': <String, Object?>{}}, status: 404);
      case _Says.bannerOnly || _Says.denied || _Says.otherKey || _Says.later:
        break;
    }
  }

  void answer() => _reply(_info(['TaskControl', 'Vault']));

  static Map<String, Object?> _info(List<String> contracts) => {
    'product': 'Porelo',
    'version': '1',
    'vendor': 'fuin.org',
    'url': 'https://porelo.ai',
    'contracts': [
      for (final each in contracts) {'contract': each, 'version': '1.0'},
    ],
  };

  /// Answers [body], [short] bytes less of it than its head says.
  void _reply(Map<String, Object?> body, {int status = 200, String type = 'application/json', int short = 0}) {
    if (_out.isClosed) return;
    final bytes = utf8.encode(jsonEncode(body));
    _out.add(utf8.encode('HTTP/1.1 $status Said\r\nContent-Type: $type\r\nContent-Length: ${bytes.length}\r\n\r\n'));
    _out.add(bytes.sublist(short));
  }

  void _finish(int code) {
    unawaited(_out.close());
    unawaited(_errors.close());
    if (!_exit.isCompleted) _exit.complete(code);
  }

  @override
  IOSink get stdin => _in;
  @override
  Stream<List<int>> get stdout => _out.stream;
  @override
  Stream<List<int>> get stderr => _errors.stream;
  @override
  Future<int> get exitCode => _exit.future;
  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    killed = true;
    _finish(-1);
    return true;
  }
}

/// The relay's standard input: a call is whole once the end of its body is there.
class _In extends Fake implements IOSink {
  _In(this.relay);
  final _Relay relay;
  final _said = StringBuffer();
  bool _asked = false;
  final _done = Completer<void>();

  @override
  void add(List<int> data) {
    _said.write(latin1.decode(data));
    if (_asked || !_said.toString().endsWith('\r\n\r\n{}')) return;
    _asked = true;
    relay._asked();
  }

  @override
  Future<void> addStream(Stream<List<int>> stream) => stream.forEach(add);

  @override
  Future<void> flush() async {}
  @override
  Future<void> close() async {
    if (!_done.isCompleted) _done.complete();
  }

  @override
  Future<void> get done => _done.future;
}

/// A listener at [address] and [port] whose errors the test gives instead of the system. It holds no port of the
/// system, so no other program on a busy machine can take one between a bind and the next.
class _Failing extends Stream<RawSocket> implements RawServerSocket {
  _Failing(this.address, this.port);

  final events = StreamController<RawSocket>();

  @override
  final InternetAddress address;

  @override
  final int port;

  @override
  Future<RawServerSocket> close() async {
    if (!events.isClosed) unawaited(events.close());
    return this;
  }

  @override
  StreamSubscription<RawSocket> listen(
    void Function(RawSocket event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => events.stream.listen(onData, onError: onError, onDone: onDone, cancelOnError: cancelOnError);
}
