@Tags(['linux'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_frontend/src/app/block_host.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/lima_setup.dart' show limaWayIn;
import 'package:porelo_frontend/src/app/lima.dart' show LimaRefused;
import 'package:porelo_frontend/src/app/login_forward.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/run_here.dart' show WorkspaceRefused;
import 'package:porelo_frontend/src/app/service_forward.dart';
import 'package:porelo_frontend/src/app/own_sockets.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/tunnel.dart';
import 'package:porelo_frontend/src/app/tunnel/ssh_command.dart' show limaKeyAlias, limaRootCommand;
import 'package:porelo_frontend/src/wire/backend.dart' show NotNow;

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

  Future<Process> serve(String hostKey, {String more = ''}) async {
    final config = File('${where.path}/sshd-$hostKey')
      ..writeAsStringSync(
        'Port $port\nListenAddress 127.0.0.1\nHostKey ${where.path}/$hostKey\nPidFile none\nStrictModes no\n'
        'AuthorizedKeysFile ${where.path}/user.pub\nPasswordAuthentication no\nKbdInteractiveAuthentication no\n'
        'UsePAM no\n$more',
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
  // Harm: a key is put into, or root is used in, another program's VM that took the port.
  test('what runs in the VM beside the kept connection is held to the same key', () async {
    final made = window();
    final (host, other) = (vm('host'), vm('other'));
    expect((await made.overLima(host, (run) => run(const ['sh', '-c', 'echo "a b"']))).out, 'a b\n');
    await expectLater(made.overLima(other, (run) => run(const ['true'])), throwsA(isA<LimaRefused>()));
    expect(socketsLeft(), isEmpty);
    Future<ProcessResult> root(Machine machine) {
      File(machine.limaKnownHosts).writeAsStringSync('${limaKeyAlias(machine)} ${machine.hostKey}\n');
      final line = [
        ...limaRootCommand(machine, const ['true']),
      ]..last = 'echo reached';
      final at = line.indexOf('-F') + 1;
      line[at] = '${where.path}/vm/work/ssh.config';
      return Process.run(line.first, line.sublist(1));
    }

    Machine named(String key) =>
        Machine.lima(name: 'build', vm: 'work', hostKey: keyAt(key), account: 'nobody-of-this-name');
    expect('${(await root(named('host'))).stdout}'.trim(), 'reached', reason: "as Lima's own account");
    expect((await root(named('other'))).exitCode, 255);
  });

  // Harm: the name kept is root's by now, and this window works as root in the VM.
  test('an account that is no longer one of a person is not used', () async {
    server?.kill();
    await server?.exitCode;
    server = await serve('host', more: 'ForceCommand echo 0\n');
    final made = window();
    final machine = Machine.lima(
      name: 'build',
      vm: 'work',
      hostKey: keyAt('host'),
      account: Platform.environment['USER'] ?? _me(),
    );
    expect(await made.raiseFor(machine), isFalse);
    expect(made.of(machine)!.problem, contains('no account of a person'));
    expect(made.of(machine)!.notNow?.otherAccount, isTrue);
  });

  test('an account that is not let in is said so, with the way to another one', () async {
    final made = window();
    final machine = Machine.lima(name: 'build', vm: 'work', hostKey: keyAt('host'), account: 'nobody-of-this-name');
    expect(await made.raiseFor(machine), isFalse);
    expect(made.of(machine)!.notNow?.otherAccount, isTrue, reason: made.of(machine)!.problem);
  });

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

  // Harm: another window's connection, or another program's, at that place is told to end, and work over it breaks off.
  test('a connection this window did not start is left alone, and the raise says so', () async {
    final machine = vm('host');
    final control = machine.controlSocket!;
    Machine.makeSocketFolderOnMac(control);
    // The same ssh to the same machine at the same place, by another configuration: not one of this window's.
    final theirs = File('${where.path}/theirs')..writeAsStringSync(config());
    final other = await Process.start(openSsh('ssh'), [
      ...['-F', theirs.path, '-M', '-N', '-o', 'ControlPath="$control"', '-o', 'ControlPersist=no'],
      machine.host,
    ]);
    addTearDown(() async {
      other.kill();
      await other.exitCode;
    });
    while (FileSystemEntity.typeSync(control) == FileSystemEntityType.notFound) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    final made = window();
    expect(await made.raiseFor(machine), isFalse);
    expect(made.of(machine)!.problem, contains('left alone'));
    expect(madeBy(other.pid, control)?..release(), isNotNull, reason: 'it still listens there');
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
    final name = folder.path.split('/').last;
    final dropped = Completer<void>();
    final settings = Settings(MemorySettingsStore());
    final machines = Machines(settings, tunnels: made, lima: mac.lima);
    addTearDown(machines.dispose);
    await machines.add(machine);
    final host = WindowBlockHost('b', machines: machines, shell: ShellModel(), settings: settings);
    addTearDown(host.dispose);
    final way = await host.connect(machine.name, BlockService(socket: '$name/s'));
    final socket = await way.open();
    expect(await utf8.decoder.bind(socket).join(), 'hello from the VM');
    way.close();
    await way.done;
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
  }, skip: Directory('/run/user/${_uid()}').existsSync() ? false : 'this account has no runtime directory');

  // Harm: a VM just set up has no daemon yet, so a way in that waits for one is never there for its passphrase; one that
  // stays leaves an ssh logged in to the VM, and one that checks no key hands the passphrase to another program.
  test('the way in for a passphrase needs no daemon, checks the key and ends with what ran over it', () async {
    final made = window();
    mac.answersWith = keyAt('host');
    var ran = 0;
    Future<int?> over(List<String> line) async {
      ran++;
      final said = await Process.run(line.first, line.sublist(1));
      expect('${said.stdout}'.trim(), 'a marker');
      return said.exitCode;
    }

    // The account that runs the tests may have a Porelo of its own, so the VM names one that is nowhere.
    final id = File('${where.path}/bin/id')..createSync(recursive: true);
    id.writeAsStringSync('#!/bin/sh\necho 4242\n');
    Process.runSync('chmod', ['755', id.path]);
    server?.kill();
    await server?.exitCode;
    server = await serve('host', more: 'SetEnv PATH=${where.path}/bin:/usr/bin:/bin\n');
    final tried = await made.trial(vm('host'));
    expect((tried.state, tried.limaUid), (TunnelState.up, 4242), reason: tried.problem);
    await tried.drop();
    final wayIn = limaWayIn(made, mac.lima);
    expect(await wayIn('work', ['echo', 'a marker'], over), 0);
    expect(socketsLeft(), isEmpty);
    await expectLater(wayIn('work', ['true'], (_) => throw const FormatException('closed')), throwsFormatException);
    expect(socketsLeft(), isEmpty);

    mac.answersWith = keyAt('other');
    await expectLater(wayIn('work', ['echo', 'a marker'], over), throwsA(isA<WorkspaceRefused>()));
    expect(ran, 1);
    expect(socketsLeft(), isEmpty);
  });

  // Harm: a Porelo that does not run in the VM reads as a broken connection, and nobody learns the line that starts it.
  test('a daemon that does not run is said so, with the line that starts it', () async {
    final machine = vm('host');
    final made = window();
    expect(await made.raiseFor(machine), isTrue, reason: made.of(machine)?.problem);
    // Its own place, since the account that runs the tests may have a socket of Porelo's, answering or left behind.
    final socket = '${where.path}/porelod.sock';
    final saysHowToStart = throwsA(
      isA<NotNow>().having((each) => each.message, 'message', contains('systemctl --user start porelod')),
    );
    await expectLater(made.refuseWithoutDaemon(machine, socket: socket), saysHowToStart);
    final daemon = await ServerSocket.bind(InternetAddress(socket, type: InternetAddressType.unix), 0);
    addTearDown(daemon.close);
    daemon.listen((connection) => connection.destroy());
    await made.refuseWithoutDaemon(machine, socket: socket);
  });
}

String _uid() => '${Process.runSync('id', ['-u']).stdout}'.trim();

String _me() => '${Process.runSync('id', ['-un']).stdout}'.trim();
