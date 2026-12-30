// Lima runs on a Mac alone, and these run its lines through a POSIX shell.
@TestOn('!windows')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/block_host.dart';
import 'package:porelo_frontend/src/app/connection_trial.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/installation_run.dart';
import 'package:porelo_frontend/src/app/lima.dart';
import 'package:porelo_frontend/src/app/lima_checks.dart';
import 'package:porelo_frontend/src/app/login_forward.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/run_here.dart';
import 'package:porelo_frontend/src/app/run_porelo.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/tunnel.dart';
import 'package:porelo_frontend/src/app/tunnel/ssh_command.dart';
import 'package:porelo_frontend/src/app/windows_vault_unlock.dart';

import '../features/support/world.dart';
import '../support/lima.dart';

void main() {
  late Desk before;
  late FakeLima mac;
  setUp(() {
    before = desk;
    desk = MacDesk(const {'HOME': '/Users/alice'});
    mac = FakeLima();
  });
  tearDown(() {
    desk = before;
    Machine.thisComputersVm = null;
  });

  Machines machinesOver(SettingsStore store) {
    final machines = Machines(
      Settings(store),
      // Nothing answers on the Mac itself.
      reach: (machine) => machine.isLima
          ? FakeBackend(const <Task>[])
          : (FakeBackend(const <Task>[])..absent = const Disconnected('Nothing answers here.')),
      tunnels: FakeTunnels(),
      lima: mac.lima,
    );
    addTearDown(machines.dispose);
    return machines;
  }

  Future<Map<String, Object?>> onlyStored(MemorySettingsStore store) async =>
      ((await store.read())['machines']! as List<Object?>).single! as Map<String, Object?>;

  group('Lima', () {
    // Harm: a Lima that fails reads as a Mac without a VM, and the person is led to make a second one.
    test('a list that fails, or does not read, is refused and never empty', () async {
      mac.listAnswer = ranWith(1, '', 'level=fatal msg="no such folder"');
      await expectLater(mac.lima.list(), throwsA(isA<LimaRefused>()));
      mac.listAnswer = ranWith(0, 'not json\n', '');
      await expectLater(mac.lima.list(), throwsA(isA<LimaRefused>()));
      mac.listAnswer = ranWith(0, '{"name":"work"}\n', '');
      await expectLater(mac.lima.list(), throwsA(isA<LimaRefused>()));
      await expectLater(Lima(isThere: (_) => false).list(), throwsA(isA<LimaRefused>()));
      mac.listAnswer = ranWith(0, '', '');
      expect(await mac.lima.list(), isEmpty);
    });

    test(
      'of the VMs that run with a Porelo it takes default, else the first listed, and asks no stopped one',
      () async {
        mac.vms = {'a': 'Stopped', 'b': 'Running', 'default': 'Running', 'c': 'Running'};
        mac.withPorelo = {'a', 'b', 'c', 'default'};
        expect((await mac.lima.lookForPorelo()).setUp?.name, 'default');
        mac.withPorelo = {'a', 'b', 'c'};
        expect((await mac.lima.lookForPorelo()).setUp?.name, 'b');
        mac.withPorelo = {'a'};
        expect((await mac.lima.lookForPorelo()).setUp, isNull);
        expect(mac.insideOf('a'), isEmpty, reason: 'limactl shell starts nothing, and a stopped VM is not asked');
      },
    );

    // Harm: default hangs once, the next VM is kept as this computer for good.
    test('one that does not say whether it has a Porelo leaves the choice open', () async {
      mac.vms = {'default': 'Running', 'b': 'Running'};
      mac.withPorelo = {'b'};
      mac.silent = {'default'};
      await expectLater(mac.lima.lookForPorelo(), throwsA(isA<LimaRefused>()));
    });

    // Harm: a setup broken off after the install leaves a machine that never answers, is told to start a daemon nobody
    // set up, and has no way back to the setup; or a VM in use is lost since its daemon does not run.
    test('whether Porelo was set up is told by what setup leaves, and a folder it cannot look into is no answer', () {
      final where = Directory.systemTemp.createTempSync('lima-s-');
      addTearDown(() {
        Process.runSync('chmod', ['-R', 'u+rwx', where.path]);
        where.deleteSync(recursive: true);
      });
      final home = '${where.path}/home';
      Directory(home).createSync();
      ProcessResult asked([Map<String, String> more = const {}]) => Process.runSync(
        '/bin/sh',
        ['-c', Lima.whetherSetUp],
        environment: {'HOME': home, 'PATH': '${where.path}/bin:/usr/bin:/bin', ...more},
        includeParentEnvironment: false,
      );
      if (!File('/usr/bin/porelo').existsSync()) expect(asked().stdout, 'none\n');
      File('${where.path}/bin/porelo')
        ..createSync(recursive: true)
        ..writeAsStringSync('#!/bin/sh\n');
      Process.runSync('chmod', ['755', '${where.path}/bin/porelo']);
      expect(asked().stdout, 'installed\n');
      Directory('$home/.local/share/porelo').createSync(recursive: true);
      expect(asked().stdout, 'installed\n', reason: 'a folder any command of Porelo may make');

      final vault = File('$home/.local/share/porelo/vault.bin')..createSync();
      expect(asked().stdout, 'set up\n');
      vault.deleteSync();
      File('${where.path}/data/porelo/vault.bin').createSync(recursive: true);
      expect(asked({'XDG_DATA_HOME': '${where.path}/data'}).stdout, 'set up\n');

      // The unit it points at is gone, as while the package is being replaced.
      final start = Link('$home/.config/systemd/user/default.target.wants/porelod.service')
        ..createSync('/nowhere/porelod.service', recursive: true);
      expect(asked().stdout, 'set up\n');
      start.deleteSync();
      expect(asked().stdout, 'installed\n');

      Process.runSync('chmod', ['000', '$home/.local/share']);
      final shut = asked();
      expect((shut.exitCode, shut.stdout), (1, ''));
      expect(shut.stderr, contains('cannot be looked into'));
      expect(asked({'HOME': ''}).exitCode, 1);
    });

    // Harm: another account of the Mac holds the port of a VM and gives its own key, which is then trusted for good.
    test('under a Lima that checks no key, one is taken only while this account listens on the port', () async {
      mac.vms = {'work': 'Running'};
      mac.config = lima221;
      final vm = await mac.lima.running('work');
      expect(await mac.lima.hostKey(vm), FakeLima.key);
      mac.listeners = [''];
      await expectLater(mac.lima.hostKey(vm), throwsA(isA<LimaRefused>()));
      mac.listeners = [FakeLima.ownListener, FakeLima.ownListener.replaceFirst('41', '42')];
      await expectLater(mac.lima.hostKey(vm), throwsA(isA<LimaRefused>()), reason: 'it changed while the key was read');
      for (final (own, all, why) in [
        ('p41\nf9\nn[::1]:52700\n', ['::1.52700', '127.0.0.1.52700'], 'its own is at another address'),
        ('p41\nf9\nn*:52700\n', ['*.52700'], 'its own is at every address, not the one Lima names'),
        (FakeLima.ownListener, ['127.0.0.1.52700', '*.52700'], "another account's is at every address"),
        (FakeLima.ownListener, ['127.0.0.1.52700', '::1.52700'], "another account's is at the other loopback"),
        (FakeLima.ownListener, ['127.0.0.1.52700', '2001:db8:1:2:3:4'], 'one is named without its port'),
        (FakeLima.ownListener, ['*.22'], 'netstat does not name what lsof does'),
      ]) {
        mac
          ..listeners = [own]
          ..allListeners = FakeLima.listening(all);
        await expectLater(mac.lima.hostKey(vm), throwsA(isA<LimaRefused>()), reason: why);
      }
      mac
        ..config = lima231
        ..listeners = [''];
      expect(await mac.lima.hostKey(vm), FakeLima.key, reason: "Lima's own ssh refuses another key there");
    });
  });

  // Harm: a limactl that hangs, and the ssh under it, stay behind each time somebody asks, until the Mac is full of them.
  group('a limactl that does not answer', () {
    late Directory where;
    late File started;
    setUp(() {
      where = Directory.systemTemp.createTempSync('lima-h-');
      addTearDown(() => where.deleteSync(recursive: true));
      started = File('${where.path}/pids');
      // Under it a second process, as limactl has an ssh.
      File('${where.path}/limactl').writeAsStringSync(
        '#!/bin/sh\nsleep 97 &\necho "\$\$ \$!" > "${started.path}.new"\nmv "${started.path}.new" "${started.path}"\nwait\n',
      );
      Process.runSync('chmod', ['700', '${where.path}/limactl']);
    });

    Future<List<int>> pids() async {
      while (!started.existsSync()) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      return [for (final each in started.readAsStringSync().trim().split(' ')) int.parse(each)];
    }

    // One that ended and was not collected yet is gone too.
    Future<bool> gone(int pid) async {
      for (var tries = 0; tries < 100; tries++) {
        final said = '${Process.runSync('ps', ['-o', 'stat=', '-p', '$pid']).stdout}'.trim();
        if (said.isEmpty || said.startsWith('Z')) return true;
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      return false;
    }

    Future<void> allGone() async {
      for (final pid in await pids()) {
        expect(await gone(pid), isTrue, reason: '$pid still runs');
      }
    }

    test('is ended with what it started once its time is over', () async {
      final lima = _At('${where.path}/limactl', answersWithin: const Duration(seconds: 1));
      await expectLater(lima.list(), throwsA(isA<LimaRefused>()));
      await allGone();
    });

    test('is ended by the checks that asked, and by nobody else', () async {
      final lima = _At('${where.path}/limactl');
      final checks = LimaChecks(
        lima: lima,
        trying: (_) async => const Trial(reached: false, words: ''),
      )..choose('work');
      unawaited(checks.check());
      final running = await pids();
      await lima.own().endPending();
      expect(Directory('/proc/${running.first}').existsSync(), isTrue, reason: "another asker's end");
      checks.dispose();
      await allGone();
    }, skip: Platform.isLinux ? false : 'reads /proc');

    test('is ended with the window', () async {
      final lima = _At('${where.path}/limactl');
      final machines = Machines(Settings(MemorySettingsStore()), tunnels: FakeTunnels(), lima: lima);
      final loading = machines.load();
      await pids();
      await machines.letGoOfTheTunnels();
      await allGone();
      await loading;
      machines.dispose();
    });
  });

  group('the entry', () {
    late Machine work;
    setUp(() => work = Machine.lima(name: 'build', vm: 'work', hostKey: FakeLima.key));

    test('it keeps the VM and its key alone, and both survive every copy', () {
      expect(work.stored, {'name': 'build', 'kind': 'lima', 'vm': 'work', 'hostKey': FakeLima.key});
      expect(Machine.fromStored(work.stored), work);
      for (final copy in [work.withDisconnected(true), work.withSocketPath('/tmp/other')]) {
        expect((copy.vm, copy.hostKey), ('work', FakeLima.key));
      }
      expect(work, isNot(Machine.lima(name: 'build', vm: 'work', hostKey: FakeLima.otherKey)));
      expect(work, isNot(Machine.lima(name: 'build', vm: 'other', hostKey: FakeLima.key)));
    });

    // Harm: a command for one VM goes over the connection of another whose name differs in a dot, and runs there.
    test('two names that read alike in a path share neither endpoint, connection nor key', () {
      final other = Machine.lima(name: 'build.1', vm: 'work', hostKey: FakeLima.key);
      final all = [
        other,
        Machine.lima(name: 'build-1', vm: 'work', hostKey: FakeLima.key),
        Machine.lima(name: 'build-1', vm: 'other', hostKey: FakeLima.key),
        other.withEndpointFor('trial'),
        Machine.lima(name: 'build.1 trial', vm: 'work', hostKey: FakeLima.key),
      ];
      for (final of in <String? Function(Machine)>[
        (each) => each.socketPath,
        (each) => each.controlSocket,
        (each) => each.limaKnownHosts,
      ]) {
        expect(all.map(of).toSet(), hasLength(all.length));
      }
      expect(Machine.fromStored(other.stored).socketPath, other.socketPath, reason: 'the same after a restart');
    });

    // Harm: an entry a later version wrote loses its fields at the next save of this one.
    test('an entry of a kind not known keeps what it holds as vm and hostKey, whatever it is', () {
      for (final held in <Map<String, Object?>>[
        {'vm': 'box', 'hostKey': 'ssh-ed25519 AAAA'},
        {
          'vm': {'id': 7},
          'hostKey': ['a', 'b'],
        },
      ]) {
        final stored = <String, Object?>{'name': 'later', 'kind': 'cloud', ...held};
        final read = Machine.fromStored(stored);
        expect(read.stored, stored);
        expect(read.withDisconnected(true).stored, {...stored, 'disconnected': true});
      }
    });

    // Harm: a name in frontend.json reaches limactl or ssh as an option, or a VM is reached without its key.
    test('one without a VM or a key it can be held to is not reached', () {
      expect(work.whyNotReachableHere, isNull);
      for (final (vm, key) in [('-x', FakeLima.key), ('', FakeLima.key), ('work', ''), ('work', 'ssh-rsa AAAA')]) {
        expect(
          Machine.lima(name: 'build', vm: vm, hostKey: key).whyNotReachableHere,
          isNotNull,
          reason: '$vm $key',
        );
      }
    });

    // Harm: with the kept connection gone, ssh connects by itself, past the key check and to whatever holds the port.
    test('every other ssh goes over the kept connection or fails', () {
      final options = work.loginSshOptions;
      expect(options, containsAllInOrder(['-F', '/dev/null']));
      expect(
        options,
        containsAll(['ControlPath="${work.controlSocket}"', 'ControlMaster=no', 'ProxyCommand=/usr/bin/false']),
      );
      expect(work.controlSocket, startsWith('/Users/alice/'));
    });

    test('an action of its installation runs there as root without a password of this window', () {
      final way = EntryWay.to(work)!;
      expect(way.asksPassword, isFalse);
      expect(way.follow('run-1')!.first, endsWith('ssh'));
    });
  });

  // Harm: an option of Lima's own file wins over the window's, and another program on the Mac is taken for the VM, or
  // Lima's shared connection is ended with the window.
  for (final (version, config) in [('2.2.1', lima221), ('2.3.1', lima231)]) {
    test('over the ssh.config of Lima $version the window keeps its own trust and its own connection', () async {
      final where = Directory.systemTemp.createTempSync('lima-g-');
      addTearDown(() => where.deleteSync(recursive: true));
      final file = File('${where.path}/ssh.config')..writeAsStringSync(config);
      final machine = Machine.lima(name: 'build', vm: 'work', hostKey: FakeLima.key);
      final command = limaCommand(machine, file.path);
      final asked = Process.runSync('ssh', ['-G', ...command.skip(1)]);
      expect(asked.exitCode, 0, reason: '${asked.stderr}');
      final said = {
        for (final line in const LineSplitter().convert('${asked.stdout}'))
          line.split(' ').first: line.split(' ').skip(1).join(' '),
      };
      expect(said['stricthostkeychecking'], anyOf('true', 'yes'));
      expect(said['nohostauthenticationforlocalhost'], 'no');
      expect(said['userknownhostsfile'], machine.limaKnownHosts);
      expect(said['globalknownhostsfile'], '/dev/null');
      expect(said['hostkeyalias'], 'porelo-lima-work');
      expect(said['hostkeyalgorithms'], 'ssh-ed25519');
      expect(said['updatehostkeys'], anyOf('false', 'no'));
      expect(said['forwardagent'], 'no');
      expect(said['controlpath'], machine.controlSocket);
      expect(said['controlpersist'], 'no');
      expect(said['port'], '52700', reason: "the port is Lima's");
    });
  }

  group('this computer', () {
    test('the VM found is listed first, kept, and has the place of a Mac without a Porelo', () async {
      mac.vms = {'work': 'Running', 'default': 'Running'};
      mac.withPorelo = {'work', 'default'};
      final store = MemorySettingsStore();
      final machines = machinesOver(store);
      await machines.load();
      expect(machines.all.map((each) => each.vm), ['default']);
      expect(machines.all.single.isHere, isTrue);
      expect(machines.poreloIsInstalledHere, isTrue);
      expect((await onlyStored(store))['vm'], 'default');
    });

    // Harm: after a restart of the app another VM is this computer, with another vault and other work.
    test('it stays the same VM over a restart, stopped, gone or not to be asked', () async {
      mac.vms = {'work': 'Running', 'other': 'Running'};
      mac.withPorelo = {'work', 'other'};
      final store = MemorySettingsStore();
      await machinesOver(store).load();
      expect(Machine.thisComputersVm?.vm, 'work');
      for (final now in [
        {'work': 'Stopped', 'other': 'Running'},
        {'other': 'Running', 'default': 'Running'},
        null,
      ]) {
        mac
          ..withPorelo = {'other', 'default'}
          ..vms = now ?? {}
          ..listAnswer = now == null ? ranWith(1, '', 'broken') : null;
        final again = machinesOver(store);
        await again.load();
        await again.lookForThisComputer();
        expect(again.all.map((each) => each.vm), ['work'], reason: '$now');
        expect(again.all.single.isAlwaysListed, isTrue);
      }
    });

    test('a Mac whose VMs have no Porelo lists none of them and says it has none', () async {
      mac.vms = {'work': 'Running'};
      final machines = machinesOver(MemorySettingsStore());
      await machines.load();
      expect(machines.all.where((each) => each.isLima), isEmpty);
      expect(machines.poreloIsInstalledHere, isFalse);
      expect(machines.lacksPorelo(machines.all.single), isTrue);
      // The first added by hand is this computer then.
      await machines.add(Machine.lima(name: 'build', vm: 'work', hostKey: FakeLima.key));
      expect(machines.all.single.isHere, isTrue);
      await machines.add(Machine.lima(name: 'again', vm: 'work', hostKey: FakeLima.key));
      expect(machines.all, hasLength(1), reason: 'a VM is one machine');
    });

    // Harm: the VM is listed under a name that is taken, and what is done on one machine's page lands on the other.
    test('the VM found has a name of its own, however many carry it', () async {
      mac.vms = {'work': 'Running'};
      mac.withPorelo = {'work'};
      final store = MemorySettingsStore();
      await store.write({
        'machines': [
          for (final name in ['work', 'Lima work']) {'name': name, 'socket': '/tmp/$name.sock'},
        ],
      });
      final machines = machinesOver(store);
      await machines.load();
      expect(machines.all.map((each) => each.name), ['Lima work 2', 'work', 'Lima work']);
      final watched = [for (final each in machines.all) machines.watching(each)];
      expect(watched.toSet(), hasLength(3));
    });

    // Harm: Lima fails once, and the person is told that this Mac has no Porelo and sets up a second one.
    test('a look that failed says why, and is made again by the next try', () async {
      mac
        ..vms = {'work': 'Running'}
        ..withPorelo = {'work'}
        ..listAnswer = ranWith(1, '', 'level=fatal msg="no such folder"');
      final machines = machinesOver(MemorySettingsStore());
      await machines.load();
      await pumpEventQueue();
      final here = machines.all.single;
      expect(machines.lacksPorelo(here), isFalse);
      expect(machines.poreloIsInstalledHere, isFalse, reason: 'nor is it known to have one');
      expect(machines.watching(here)?.notNow?.message, contains('no such folder'));
      // Lima answers again, and there is none.
      final vms = mac.vms;
      mac
        ..listAnswer = null
        ..vms = {};
      await machines.watching(here)!.connect();
      expect(machines.lacksPorelo(here), isTrue);
      mac
        ..listAnswer = ranWith(1, '', 'broken')
        ..vms = vms;
      await machines.lookForThisComputer();
      expect(machines.lacksPorelo(here), isFalse);
      mac.listAnswer = null;
      await machines.watching(here)!.connect();
      expect(machines.all.single.vm, 'work');
    });

    // Harm: with a VM as this computer, unlocking a host's vault starts a program the Mac does not have.
    test("a host's vault is opened with the Mac's own key agent, with a VM kept as without one", () async {
      mac.vms = {'work': 'Running'};
      mac.withPorelo = {'work'};
      final machines = machinesOver(MemorySettingsStore());
      await machines.load();
      expect(machines.poreloIsInstalledHere, isTrue);
      expect(hostUnlockerHere(poreloHere: () => machines.poreloIsInstalledHere), isA<WindowsHostUnlocker>());
    });

    // Harm: the VM of a setup that was broken off is this computer for good: it never answers and cannot be set up.
    test('a VM where Porelo is only installed is not kept, and is where the setup goes on', () async {
      mac
        ..vms = {'default': 'Running', 'work': 'Running'}
        ..withPorelo = {'default', 'work'}
        ..neverSetUp = {'default', 'work'};
      final store = MemorySettingsStore();
      final machines = machinesOver(store);
      await machines.load();
      expect(machines.lacksPorelo(machines.all.single), isTrue);
      expect((await store.read())['machines'], isNull);
      final checks = LimaChecks(
        lima: mac.lima,
        trying: (_) async => const Trial(reached: false, words: 'Nothing answers.', nothingServing: true),
      )..choose('default');
      addTearDown(checks.dispose);
      await checks.check();
      expect((checks.findings.last.check, checks.lacksPorelo), (LimaCheck.daemon, true));
      // Set up in one of them since, whether its daemon runs or not.
      mac.neverSetUp = {'default'};
      await machines.lookForThisComputer();
      expect(machines.all.single.vm, 'work');
    });

    // Harm: an organization's command runs in another VM than this computer's, or a missing connection is taken for a
    // refusal of Porelo's.
    test("Porelo's command line runs in it over the kept connection, or is not started", () async {
      final ran = <List<String>>[];
      final run = poreloRunner(
        run: (program, arguments, {inDirectory, environment = const {}, input, encoding = utf8}) async {
          ran.add([program, ...arguments]);
          return ranWith(0, '', '');
        },
      );
      await expectLater(run('porelo', const ['x']), throwsA(isA<PoreloNotStarted>()));
      final machine = Machine.thisComputersVm = Machine.lima(name: 'build', vm: 'work', hostKey: FakeLima.key);
      await expectLater(run('porelo', const ['x']), throwsA(isA<PoreloNotStarted>()));
      expect(ran, isEmpty);
      final master = cardMaster;
      addTearDown(() => cardMaster = master);
      cardMaster = (control) => control == machine.controlSocket ? 7 : null;
      await run('porelo', const ['x']);
      expect(ran.single, containsAll([...machine.loginSshOptions, 'lima-work']));
      expect(thisComputersMachine(), machine);
    });
  });

  group('another host key', () {
    late MemorySettingsStore store;
    late Machines machines;
    setUp(() async {
      mac.vms = {'work': 'Running'};
      mac.withPorelo = {'work'};
      store = MemorySettingsStore();
      machines = machinesOver(store);
      await machines.load();
      mac.answersWith = FakeLima.otherKey;
    });

    Future<Object?> storedKey() async => (await onlyStored(store))['hostKey'];

    test('the key looked at is kept and connected with', () async {
      final seen = await machines.lookAtItsKey(machines.all.single);
      expect(await storedKey(), FakeLima.key, reason: 'looking takes nothing');
      await machines.takeItsKey(seen);
      expect(machines.all.single.hostKey, FakeLima.otherKey);
      expect(Machine.thisComputersVm, machines.all.single);
      expect(await storedKey(), FakeLima.otherKey);
    });

    // Harm: the person agrees to one key and another is kept.
    test('one that changed since it was looked at is not taken', () async {
      final seen = await machines.lookAtItsKey(machines.all.single);
      mac.answersWith = FakeLima.key;
      await expectLater(machines.takeItsKey(seen), throwsA(isA<WorkspaceRefused>()));
      expect(await storedKey(), FakeLima.key);
    });

    // Harm: a late yes writes a key into an entry that was changed or taken off meanwhile.
    test('one for an entry changed meanwhile is dropped, before and while it is read again', () async {
      final old = machines.all.single;
      final seen = await machines.lookAtItsKey(old);
      await machines.takeItsKey(seen);
      await expectLater(machines.takeItsKey(seen), throwsA(isA<WorkspaceRefused>()));
      expect(machines.all.single.hostKey, FakeLima.otherKey);
    });

    // Harm: a key that could not be saved counts until the window closes, and the old one is back after it.
    test('a save that fails leaves the old key', () async {
      final failing = _Failing(await store.read());
      final again = machinesOver(failing);
      await again.load();
      final seen = await again.lookAtItsKey(again.all.single);
      failing.fails = true;
      await expectLater(again.takeItsKey(seen), throwsA(isA<FileSystemException>()));
      expect(again.all.single.hostKey, FakeLima.key);
      expect(Machine.thisComputersVm?.hostKey, FakeLima.key);
    });
  });

  group('the checks before one is watched', () {
    LimaChecks checks({Future<Trial> Function(Machine)? trying}) {
      final made = LimaChecks(
        lima: mac.lima,
        trying: trying ?? (_) async => const Trial(reached: true, words: 'Reached.'),
      );
      addTearDown(made.dispose);
      return made;
    }

    test('all pass one by one, and the VM is ready with its key', () async {
      mac.vms = {'work': 'Running'};
      mac.withPorelo = {'work'};
      final made = checks()..choose('work');
      await made.check();
      expect(made.findings.map((each) => (each.check, each.passed)), [
        for (final each in LimaCheck.values) (each, true),
      ]);
      expect(made.ready, (vm: 'work', hostKey: FakeLima.key));
    });

    test('a stopped VM ends them, and nothing is asked of it', () async {
      mac.vms = {'lab': 'Stopped'};
      final made = checks()..choose('lab');
      await made.check();
      expect(made.findings.last, isA<LimaFinding>().having((each) => each.check, 'check', LimaCheck.runs));
      expect(made.ready, isNull);
      expect(made.lacksPorelo, isFalse);
      expect(mac.insideOf('lab'), isEmpty);
    });

    test('a VM without a Porelo, or one that does not answer, is where one can be set up', () async {
      mac.vms = {'work': 'Running'};
      var trial = const Trial(reached: false, words: 'Nothing answers.', nothingServing: true);
      final made = checks(trying: (_) async => trial)..choose('work');
      await made.check();
      expect((made.findings.last.check, made.lacksPorelo), (LimaCheck.porelo, true));
      mac.withPorelo = {'work'};
      await made.check();
      expect((made.findings.last.check, made.lacksPorelo, made.ready), (LimaCheck.daemon, true, null));
      trial = const Trial(reached: false, words: 'Its answer could not be read.');
      await made.check();
      expect((made.findings.last.check, made.lacksPorelo), (LimaCheck.daemon, false), reason: 'one answers there');
    });

    // Harm: a VM that was not reached is taken for one without Porelo, and the setup runs over the one that is there.
    test('one that was not reached is not where one can be set up', () async {
      mac.vms = {'work': 'Running'};
      mac.withPorelo = {'work'};
      final made = checks(trying: (_) async => const Trial(reached: false, words: 'Another host key.'))..choose('work');
      await made.check();
      expect((made.findings.last.words, made.lacksPorelo), ('Another host key.', false));
    });

    // Harm: the checks of one VM make another one ready to watch.
    test('what comes in after another VM was chosen is dropped', () async {
      mac.vms = {'work': 'Running', 'other': 'Running'};
      mac.withPorelo = {'work'};
      final trial = Completer<Trial>();
      final made = checks(trying: (_) => trial.future)..choose('work');
      final going = made.check();
      await pumpEventQueue();
      made.choose('other');
      trial.complete(const Trial(reached: true, words: 'Reached.'));
      await going;
      expect(made.findings, isEmpty);
      expect((made.chosen, made.ready, made.busy), ('other', null, false));
    });
  });

  // Harm: a daemon whose answer does not read, or a connection that broke, is called a Porelo that does not run, and the
  // person starts or installs one over it.
  test('only a daemon that is not there is said not to run', () async {
    final machine = Machine.lima(name: 'build', vm: 'work', hostKey: FakeLima.key);
    final tunnels = _Raised();
    addTearDown(tunnels.dispose);
    Future<Trial> trial(Disconnected found) =>
        tryAMachine(machine, reach: (_) => FakeBackend(const <Task>[])..absent = found, tunnels: tunnels);
    const starts = 'systemctl --user start porelod';
    var said = await trial(const UnreadableAnswer('product is missing'));
    expect(said.words, allOf(contains('product is missing'), isNot(contains(starts))));
    expect(said.nothingServing, isFalse);
    said = await trial(const Disconnected('the stream ended without its last answer'));
    expect(said.words, allOf(contains('the stream ended'), isNot(contains(starts))));
    expect(said.nothingServing, isFalse);
    tunnels.missing = true;
    said = await trial(const Disconnected('the stream ended without its last answer'));
    expect(said.words, contains(starts));
    expect(said.nothingServing, isTrue);
  });

  test('the VM is this computer, and neither its commands nor its ports are the own ones of the Mac', () {
    final machine = Machine.thisComputersVm = Machine.lima(name: 'build', vm: 'work', hostKey: FakeLima.key);
    expect(WindowBlockHost.isHere(machine), isTrue);
    expect(machine.isThisComputer, isFalse);
    expect(machine.sharesPortsHere, isFalse);
  });
}

/// A Lima whose `limactl` is at [limactl], run for real.
class _At extends Lima {
  _At(this.limactl, {super.answersWithin});

  @override
  final String limactl;
}

/// Tunnels whose connections are up at once.
class _Raised extends FakeTunnels {
  bool missing = false;

  @override
  Future<Tunnel> trial(Machine machine) async => Tunnel(machine)..state = TunnelState.up;

  @override
  Future<bool> daemonIsMissing(Machine machine, {required Tunnel over, String? socket}) async => missing;
}

class _Failing extends MemorySettingsStore {
  _Failing(super.stored);

  bool fails = false;

  @override
  Future<void> write(Map<String, Object?> values) async {
    if (fails) throw const FileSystemException('No space left');
    await super.write(values);
  }
}
