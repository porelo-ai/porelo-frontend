import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/login_forward.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/service_forward.dart';
import 'package:porelo_frontend/src/app/tunnel.dart';
import 'package:porelo_host/porelo_host.dart' show HostCardSsh;

const _key = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';

/// macOS, where the window has no proof yet of who opened a connection or who made a socket.
///
/// Harm, of every test here: a host's service or a sign-in is forwarded to a loopback port that every account of the
/// Mac reaches, or a connection whose socket nobody proved reads as up.
void main() {
  late Directory where;
  late List<List<String>> started;
  final loginBefore = startLoginForward;
  final masterBefore = cardMaster;
  final askBefore = askTheMachine;
  final linux = desk;

  Future<Process> start(List<String> command) async {
    started.add(command);
    throw ProcessException(command.first, command.sublist(1), 'a stand-in');
  }

  setUp(() {
    where = Directory.systemTemp.createTempSync('nf-');
    if (!Platform.isWindows) Process.runSync('chmod', ['700', where.path]);
    started = [];
    desk = Desk.of('macos', {'HOME': where.path});
    startLoginForward = start;
    cardMaster = (_) => pid;
    askTheMachine = (command, _) async {
      started.add(command);
      return ProcessResult(0, 0, '', '');
    };
    addTearDown(() {
      desk = linux;
      startLoginForward = loginBefore;
      cardMaster = masterBefore;
      askTheMachine = askBefore;
      where.deleteSync(recursive: true);
    });
  });

  Machine plain() => Machine(
    name: 'build',
    socketPath: '${where.path}/b',
    host: 'user@build',
    remoteSocket: '/run/user/1001/porelo/porelod.sock',
  );

  Machine card() => Machine.fromHostCard(
    HostCardSsh(
      name: 'alpha',
      address: 'alpha.example.org',
      sshPort: 22,
      hostKey: _key,
      login: 'alice',
      publicKey: _key,
    ),
    socketPath: '${where.path}/d',
    sshConfig: '${where.path}/porelo/ssh/alpha.conf',
  );

  for (final (what, machine) in [('a machine over ssh', plain), ('a machine of a host card', card)]) {
    test('$what is refused in words, and no ssh is started', () async {
      final tunnels = Tunnels(
        configEnvironment: {'XDG_CONFIG_HOME': where.path},
        keyAvailable: (_) async => true,
        portsAvailable: (_) async {},
        run: (command) async {
          started.add(command);
          return ProcessResult(0, 1, '', '');
        },
        start: start,
      );
      addTearDown(tunnels.dispose);

      expect(await tunnels.raiseFor(machine()), isFalse);

      expect(started, isEmpty);
      expect(tunnels.of(machine())?.state, TunnelState.down);
      expect(tunnels.of(machine())?.problem, contains('macOS'));
    });

    test('a sign-in on $what is not forwarded, and no ssh is started', () async {
      await expectLater(
        raiseLoginForward(machine(), 45678),
        throwsA(isA<ForwardRefused>().having((it) => it.words, 'words', contains('macOS'))),
      );
      expect(started, isEmpty);
    });
  }

  test('a service of a host is not forwarded, even with a connection held, and no ssh is started', () async {
    await expectLater(
      forwardService(
        card(),
        const BlockService(socket: 'porelo-planner/planner.sock'),
        uid: 1001,
        dropped: Completer<void>().future,
      ),
      throwsA(isA<BlockConnectRefused>().having((it) => it.toString(), 'words', contains('macOS'))),
    );
    expect(started, isEmpty);
  });

  // Harm: a machine is saved with an endpoint in a folder no Mac has, and never connects once it can.
  test('a stored machine gets no endpoint under a runtime folder', () {
    final stored = Machine.fromStored(const {
      'name': 'build',
      'host': 'user@build',
      'remoteSocket': '/run/user/1001/porelo/porelod.sock',
    }, environment: const {});

    expect(stored.socketPath, isEmpty);
  });
}
