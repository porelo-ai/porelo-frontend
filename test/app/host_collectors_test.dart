@Tags(['linux'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_block/trace.dart';
import 'package:porelo_frontend/src/app/host_collectors.dart';
import 'package:porelo_frontend/src/app/login_forward.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/service_forward.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/tunnel.dart';
import 'package:porelo_frontend/src/telemetry/telemetry.dart';
import 'package:porelo_host/porelo_host.dart' show HostCardSsh;

import '../features/support/world.dart' show FakeBackend;

const _cardKey = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';

/// The tunnels as the test sets them, telling as the real ones do.
class _Tunnels extends Tunnels {
  final _held = <String, Tunnel>{};

  void set(Machine machine, TunnelState state) {
    _held.putIfAbsent(machine.name, () => Tunnel(machine)).state = state;
    notifyListeners();
  }

  @override
  Tunnel? of(Machine machine) => _held[machine.name];

  @override
  bool manages(Machine machine) => _held.containsKey(machine.name);

  @override
  Future<bool> raiseFor(Machine machine, {bool onItsOwn = false}) async => of(machine)?.state == TunnelState.up;
}

/// Keeps what it is told, in order.
class _Telemetry implements Telemetry {
  final told = <String>[];
  final open = <String, Future<Socket> Function()>{};

  @override
  void hostCame(String machine, Future<Socket> Function() open) {
    told.add('came $machine');
    this.open[machine] = open;
  }

  @override
  void hostWent(String machine) => told.add('went $machine');

  @override
  void line(SentLine line) {}

  @override
  void ended(EndedSpan span) {}
}

void main() {
  late Directory where;
  late Machine card;
  late _Tunnels tunnels;
  late Machines machines;
  late ValueNotifier<TraceChoice> choice;
  late _Telemetry telemetry;
  late HostCollectors collectors;
  late List<String> forwarded;
  late List<String> cancelled;
  late int farAnswer;
  late int asked;
  late int master;
  final sockets = <String, ServerSocket>{};
  final startedBefore = startLoginForward;
  final masterBefore = cardMaster;
  final askBefore = askTheMachine;

  setUp(() async {
    where = Directory.systemTemp.createTempSync('hc-');
    // A folder of the account alone, as its runtime directory is: the window removes a socket only from such a one.
    Process.runSync('chmod', ['700', where.path]);
    card = Machine.fromHostCard(
      HostCardSsh(
        name: 'alpha',
        address: 'alpha.example.org',
        sshPort: 22,
        hostKey: _cardKey,
        login: 'alice',
        publicKey: _cardKey,
      ),
      socketPath: '${where.path}/d',
      sshConfig: '${where.path}/ssh/alpha.conf',
    );
    forwarded = [];
    cancelled = [];
    farAnswer = 0;
    asked = 0;
    // This process stands in for the card's master: it binds the socket named and answers each connection.
    master = pid;
    cardMaster = (_) => master;
    startLoginForward = (command) async {
      final way = command[command.indexOf('-L') + 1];
      final local = way.split(':').first;
      if (command[command.indexOf('-O') + 1] == 'forward') {
        forwarded.add(way);
        final socket = sockets[local] = await ServerSocket.bind(
          InternetAddress(local, type: InternetAddressType.unix),
          0,
        );
        var answered = 0;
        socket.listen((connection) {
          connection.listen((_) {}, onError: (Object _) {});
          connection.add(utf8.encode('hello ${++answered}\n'));
          unawaited(connection.close().then((_) {}, onError: (Object _) {}));
        });
      } else {
        cancelled.add(way);
        await sockets.remove(local)?.close();
      }
      return Process.start('true', const []);
    };
    askTheMachine = (command, limit) async {
      asked++;
      return ProcessResult(0, farAnswer, '', '');
    };
    tunnels = _Tunnels();
    machines = Machines(Settings(MemorySettingsStore()), reach: (_) => FakeBackend(const []), tunnels: tunnels);
    await machines.load();
    await machines.add(card);
    choice = ValueNotifier(TraceChoice.automatic);
    telemetry = _Telemetry();
    collectors = HostCollectors(machines, telemetry, choice);
  });

  tearDown(() async {
    await collectors.letGo();
    machines.dispose();
    choice.dispose();
    startLoginForward = startedBefore;
    cardMaster = masterBefore;
    askTheMachine = askBefore;
    for (final each in sockets.values) {
      await each.close();
    }
    sockets.clear();
    where.deleteSync(recursive: true);
  });

  Future<void> until(bool Function() holds) async {
    for (var tries = 0; tries < 100 && !holds(); tries++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(holds(), isTrue);
  }

  Future<String> readOne() async {
    final socket = await telemetry.open['alpha']!();
    final said = await utf8.decoder.bind(socket).join().timeout(const Duration(seconds: 5));
    socket.destroy();
    return said;
  }

  final refused = throwsA(isA<BlockConnectRefused>());

  // Harm: a block names the collector's socket and reads or fills it, past the runtime directory it is held to.
  test('a block cannot reach the collector of a host', () async {
    tunnels.set(card, TunnelState.up);
    for (final socket in [
      collectorSocket,
      collectorSocket.substring(1),
      '../..$collectorSocket',
      '../../porelo-telemetry/otlp.sock',
      'porelo/../../../porelo-telemetry/otlp.sock',
    ]) {
      try {
        final way = await forwardService(
          card,
          BlockService(socket: socket),
          uid: 1006,
          dropped: Completer<void>().future,
        );
        way.close();
      } on BlockConnectRefused catch (refused) {
        expect(refused.failure, BlockConnectFailure.wrongUse, reason: socket);
      }
    }
    expect(forwarded.where((way) => !way.split(':').last.startsWith('/run/user/1006/') || way.contains('..')), isEmpty);
  });

  // Harm: what the window recorded goes to another socket than the host's collector, or two batches share one
  // connection and mix.
  test('each call opens one new connection over one forward to the fixed path, raised on the first', () async {
    tunnels.set(card, TunnelState.up);
    expect(telemetry.told, ['came alpha']);
    expect((asked, forwarded.length), (0, 0));

    final both = await Future.wait([readOne(), readOne()]);
    expect(both.toSet(), hasLength(2));
    expect(forwarded.single, endsWith(':/run/porelo-telemetry/otlp.sock'));
  });

  // Harm: records of a host whose collector is absent count as sent, or one started later is never reached.
  test('an absent collector is thrown, nothing is forwarded, and one started later is reached', () async {
    tunnels.set(card, TunnelState.up);
    farAnswer = 1;
    await expectLater(telemetry.open['alpha']!(), refused);
    expect(forwarded, isEmpty);

    farAnswer = 0;
    expect(await readOne(), startsWith('hello '));
  });

  // Harm: records meant for one host go on over a connection that is gone, to whatever comes at its place next.
  test('a dropped connection ends the way, and a new one gives another', () async {
    tunnels.set(card, TunnelState.up);
    await readOne();
    final old = telemetry.open['alpha']!;

    tunnels.set(card, TunnelState.down);
    expect(telemetry.told, ['came alpha', 'went alpha']);
    await expectLater(old(), refused);
    await until(() => cancelled.length == 1);

    tunnels.set(card, TunnelState.up);
    expect(telemetry.told, ['came alpha', 'went alpha', 'came alpha']);
    await expectLater(old(), refused);
  });

  // Harm: a master replaced between two looks keeps the old way, over which nothing is reached any more.
  test('a replaced connection ends the way and gives a new one', () async {
    tunnels.set(card, TunnelState.up);
    master = pid + 1;
    tunnels.set(card, TunnelState.up);
    expect(telemetry.told, ['came alpha', 'went alpha', 'came alpha']);
  });

  // Harm: a machine the person forgot is still sent what the window records.
  test('a forgotten machine ends the way', () async {
    tunnels.set(card, TunnelState.up);
    await machines.forget(card);
    expect(telemetry.told, ['came alpha', 'went alpha']);
  });

  // Harm: a person turned traces off, and the window still reaches into their hosts for them.
  test('while off nothing is told, asked or forwarded, and turning it off lets the forward go', () async {
    choice.value = TraceChoice.off;
    tunnels.set(card, TunnelState.up);
    expect(telemetry.told, isEmpty);
    expect((asked, forwarded.length), (0, 0));

    choice.value = TraceChoice.automatic;
    await readOne();
    final old = telemetry.open['alpha']!;
    choice.value = TraceChoice.off;
    expect(telemetry.told, ['came alpha', 'went alpha']);
    await until(() => cancelled.length == 1);
    await expectLater(old(), refused);
    expect(forwarded, hasLength(1));
  });

  // Harm: the window ends and leaves its forward on the master, or a machine that comes up meanwhile raises one more.
  test('letting go cancels the forward before it ends, and nothing is followed after', () async {
    tunnels.set(card, TunnelState.up);
    await readOne();
    await collectors.letGo();
    expect(cancelled, hasLength(1));

    tunnels.set(card, TunnelState.up);
    expect(telemetry.told, ['came alpha', 'went alpha']);
  });
}
