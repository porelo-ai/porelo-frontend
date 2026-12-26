@Tags(['linux'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_frontend/src/app/block_host.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/login_forward.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/service_forward.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/tunnel.dart';

import '../support/lima.dart';

/// The window's connection into a Lima VM with the real `ssh` against a real `sshd` on this computer's own address,
/// where a VM's port is. `limactl` alone is stood in for.
void main() {
  late Directory where;
  late Desk before;
  late FakeLima mac;
  Process? server;
  late int port;
  final tunnels = <Tunnels>[];

  String keyAt(String name) =>
      (File('${where.path}/$name.pub').readAsStringSync().split(' ')..length = 2).join(' ').trim();

  Future<Process> serve(String hostKey) async {
    final config = File('${where.path}/sshd-$hostKey')
      ..writeAsStringSync(
        'Port $port\nListenAddress 127.0.0.1\nHostKey ${where.path}/$hostKey\nPidFile none\nStrictModes no\n'
        'AuthorizedKeysFile ${where.path}/user.pub\nPasswordAuthentication no\nKbdInteractiveAuthentication no\n'
        'UsePAM no\n',
      );
    final started = await Process.start('/usr/sbin/sshd', ['-D', '-e', '-f', config.path]);
    unawaited(started.stdout.drain<void>());
    final said = <String>[];
    final listens = Completer<void>();
    started.stderr.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
      said.add(line);
      if (line.contains('Server listening') && !listens.isCompleted) listens.complete();
    });
    unawaited(
      started.exitCode.then((code) {
        if (!listens.isCompleted) listens.completeError(StateError('sshd ended with $code: ${said.join('\n')}'));
      }),
    );
    await listens.future;
    return started;
  }

  // As Lima 2.2.1 writes it: every check of the host key switched off.
  String config() => lima221
      .replaceAll('/Users/alice/.lima/_config/user', '${where.path}/user')
      .replaceAll('/Users/alice/.lima/work/ssh.sock', '${where.path}/lima.sock')
      .replaceAll('User alice', 'User ${Platform.environment['USER'] ?? _me()}')
      .replaceAll('Port 52700', 'Port $port');

  setUp(() async {
    where = Directory.systemTemp.createTempSync('lm-');
    Process.runSync('chmod', ['700', where.path]);
    before = desk;
    desk = MacDesk({'HOME': where.path, 'XDG_CACHE_HOME': where.path});
    for (final name in ['host', 'other', 'user']) {
      final made = Process.runSync('ssh-keygen', ['-q', '-t', 'ed25519', '-N', '', '-f', '${where.path}/$name']);
      expect(made.exitCode, 0, reason: '${made.stderr}');
    }
    final free = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    port = free.port;
    await free.close();
    server = await serve('host');
    Directory('${where.path}/vm/work').createSync(recursive: true);
    File('${where.path}/vm/work/ssh.config').writeAsStringSync(config());
    mac = FakeLima()
      ..folder = '${where.path}/vm'
      ..vms = {'work': 'Running'}
      ..withPorelo = {'work'};
  });

  tearDown(() async {
    for (final each in tunnels) {
      await each.dropEverything();
      each.dispose();
    }
    tunnels.clear();
    server?.kill();
    await server?.exitCode;
    desk = before;
    Machine.thisComputersVm = null;
    where.deleteSync(recursive: true);
  });

  Tunnels window() {
    final made = Tunnels(lima: mac.lima);
    tunnels.add(made);
    return made;
  }

  Machine vm(String key) => Machine.lima(name: 'build', vm: 'work', hostKey: keyAt(key));

  List<String> socketsLeft() => [
    for (final each in Directory('${where.path}/porelo/ssh').listSync(followLinks: false)) each.path.split('/').last,
  ];

  test('it is one ssh of the window, everything goes over it, and it ends with the window', () async {
    final machine = vm('host');
    final made = window();
    expect(await made.raiseFor(machine), isTrue, reason: made.of(machine)?.problem);
    expect(await made.loginUidOn(machine), int.parse(_uid()));
    expect(made.of(machine)!.machine.readableByOthers, isFalse);
    expect(cardMaster(machine.controlSocket!), isNotNull);
    expect(FileSystemEntity.typeSync('${where.path}/lima.sock'), FileSystemEntityType.notFound, reason: "Lima's own");
    // Harm: closing the window leaves an ssh logged in to the VM, and its sockets for the next one to trip over.
    await made.dropEverything();
    expect(socketsLeft(), isEmpty);
    final after = await Process.run(openSsh('ssh'), [...machine.loginSshOptions, machine.host, 'true']);
    expect(after.exitCode, 255, reason: 'no other ssh connects by itself once the kept connection is gone');
  });

  // Harm: another program on the port of the VM is logged in to as the VM and handed the person's work and tokens.
  test('another host key on the port is refused in words of its own, and taken only once kept', () async {
    final made = window();
    final wrong = vm('other');
    expect(await made.raiseFor(wrong), isFalse);
    expect(made.of(wrong)!.notNow?.anotherKey, isTrue, reason: made.of(wrong)!.problem);
    expect(cardMaster(wrong.controlSocket!), isNull);
    await made.dropFor(wrong);
    expect(await made.raiseFor(vm('host')), isTrue);
  });

  // Harm: the page says the connection broke, and nobody learns that the VM was stopped and how to start it.
  test('a VM stopped under it is said so, and reached again at its new port with the same key', () async {
    final machine = vm('host');
    final made = window();
    expect(await made.raiseFor(machine), isTrue, reason: made.of(machine)?.problem);
    final master = cardMaster(machine.controlSocket!)!;
    Process.killPid(master);
    for (var wait = 0; wait < 100 && made.of(machine)!.state == TunnelState.up; wait++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    mac.vms = {'work': 'Stopped'};
    expect(await made.raiseFor(machine), isFalse);
    expect(made.of(machine)!.notNow?.stopped, isTrue);
    mac.vms = {};
    expect(await made.raiseFor(machine), isFalse);
    expect(made.of(machine)!.notNow?.stopped, isFalse);
    server?.kill();
    await server?.exitCode;
    final free = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    port = free.port;
    await free.close();
    server = await serve('host');
    File('${where.path}/vm/work/ssh.config').writeAsStringSync(config());
    mac.vms = {'work': 'Running'};
    expect(await made.raiseFor(machine), isTrue, reason: made.of(machine)?.problem);
  });

  // Harm: an ssh of a run that was killed holds the place, and the VM cannot be reached until the Mac restarts.
  test('what an earlier run left behind is ended first', () async {
    final machine = vm('host');
    final first = Tunnel(machine, lima: mac.lima);
    await first.raise();
    expect(first.state, TunnelState.up, reason: first.problem);
    final left = cardMaster(machine.controlSocket!)!;
    Tunnel.forgetMastersForTest();
    final made = window();
    expect(await made.raiseFor(machine), isTrue, reason: made.of(machine)?.problem);
    expect(cardMaster(machine.controlSocket!), isNot(left));
    expect(Directory('/proc/$left').existsSync(), isFalse);
  });

  // Harm: the planner's service in the VM is looked for on the Mac, where nothing or another program answers.
  test('a service in the VM is reached over the kept connection by the connection a block opens', () async {
    final uid = int.parse(_uid());
    final runtime = Directory('/run/user/$uid');
    final folder = runtime.createTempSync('lima-test-');
    final service = await ServerSocket.bind(InternetAddress('${folder.path}/s', type: InternetAddressType.unix), 0);
    addTearDown(() async {
      await service.close();
      folder.deleteSync(recursive: true);
    });
    service.listen((connection) {
      connection.write('hello from the VM');
      unawaited(connection.close().then((_) {}, onError: (Object _) {}));
    });
    final machine = vm('host');
    final made = window();
    expect(await made.raiseFor(machine), isTrue, reason: made.of(machine)?.problem);
    Machine.thisComputersVm = machine;
    expect(WindowBlockHost.isHere(machine), isTrue, reason: 'even where it is this computer');
    final machines = Machines(Settings(MemorySettingsStore()), tunnels: made, lima: mac.lima);
    addTearDown(machines.dispose);
    final name = folder.path.split('/').last;
    final dropped = Completer<void>();
    final way = await forwardService(
      machine,
      BlockService(socket: '$name/s'),
      uid: await made.loginUidOn(machine),
      dropped: dropped.future,
    );
    final socket = await way.open();
    expect(await utf8.decoder.bind(socket).join(), 'hello from the VM');
    await expectLater(
      forwardService(
        machine,
        BlockService(socket: '$name/none'),
        uid: uid,
        dropped: dropped.future,
      ),
      throwsA(isA<BlockConnectRefused>().having((each) => each.failure, 'failure', BlockConnectFailure.absent)),
    );
    dropped.complete();
    await way.done;
  }, skip: Directory('/run/user/${_uid()}').existsSync() ? false : 'this account has no runtime directory');

  test('a daemon that does not run is said so, with the line that starts it', () async {
    final machine = vm('host');
    final made = window();
    expect(await made.raiseFor(machine), isTrue, reason: made.of(machine)?.problem);
    if (FileSystemEntity.typeSync('/run/user/${_uid()}/porelo/porelod.sock') != FileSystemEntityType.notFound) return;
    await expectLater(
      made.refuseWithoutDaemon(machine),
      throwsA(predicate((error) => '$error'.contains('systemctl --user start porelod'))),
    );
  });
}

String _uid() => '${Process.runSync('id', ['-u']).stdout}'.trim();

String _me() => '${Process.runSync('id', ['-un']).stdout}'.trim();
