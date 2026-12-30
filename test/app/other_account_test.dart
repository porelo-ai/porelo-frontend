@Tags(['linux'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/connection_trial.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/installation_commands.dart';
import 'package:porelo_frontend/src/app/installation_run.dart';
import 'package:porelo_frontend/src/app/lima.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/other_account.dart';
import 'package:porelo_frontend/src/app/root_way.dart';
import 'package:porelo_frontend/src/app/run_here.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/tunnel.dart';
import 'package:porelo_frontend/src/app/tunnel/ssh_command.dart';

import '../features/support/world.dart';
import '../support/lima.dart';

/// The VM as [OtherAccount] meets it: the scripts run for real, in a home of the test's own and as nobody else.
class _Vm extends Tunnels {
  _Vm(this.home, {required super.lima});

  final Directory home;

  /// What ran, by its script, with the machine it ran over.
  final ran = <String>[];

  /// The scripts the connection breaks after, though they ran.
  final breaksAfter = <String>{};

  /// The scripts the connection breaks before.
  final breaksBefore = <String>{};

  /// What becomes of a script before it runs.
  String Function(String script) script = (script) => script;

  /// How far Porelo is in the account.
  String has = 'set up';

  @override
  Future<T> overLima<T>(Machine machine, Future<T> Function(Future<Ran> Function(List<String>)) work) =>
      work((command) async {
        expect(machine.account, isEmpty, reason: "Lima's own account is the one that may become root");
        expect(command.take(4), ['sudo', '-n', 'sh', '-c']);
        expect(command[6], 'journey');
        final inside = command.sublist(7);
        final script = inside[2];
        inside[2] = this.script(script);
        ran.add(
          script == Lima.whetherSetUp
              ? 'look'
              : script == OtherAccount.letInScript
              ? 'let in'
              : 'take out',
        );
        if (breaksBefore.contains(ran.last)) throw const LimaRefused('The connection broke.');
        if (script == Lima.whetherSetUp) return ranWith(0, 'a word of a profile\n$has\n', '');
        final ended = Process.runSync(
          inside.first,
          inside.sublist(1),
          environment: {'HOME': home.path, 'PATH': '/usr/bin:/bin'},
          includeParentEnvironment: false,
        );
        if (breaksAfter.contains(ran.last)) throw const LimaRefused('The connection broke.');
        return ranWith(ended.exitCode, '${ended.stdout}', '${ended.stderr}');
      });
}

/// A store whose writes are lost without a word, as a file store's are on a full disk.
class _FullStore extends MemorySettingsStore {
  bool full = false;

  /// What happens once, in the middle of the next write.
  void Function()? meanwhile;

  @override
  Future<void> write(Map<String, Object?> values) async {
    final happens = meanwhile;
    meanwhile = null;
    happens?.call();
    if (!full) await super.write(values);
  }
}

void main() {
  late Directory home;
  late FakeLima mac;
  late _Vm vm;
  late Desk before;
  const key = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIExampleKeyOfLima';
  File keys() => File('${home.path}/.ssh/authorized_keys');

  setUp(() {
    before = desk;
    desk = MacDesk({'HOME': '/Users/alice', 'XDG_CACHE_HOME': '/Users/alice/.cache'});
    home = Directory.systemTemp.createTempSync('acc-');
    mac = FakeLima();
    vm = _Vm(home, lima: Lima(read: (path) => path.endsWith('.pub') ? '$key lima\n' : lima231));
  });
  tearDown(() {
    desk = before;
    vm.dispose();
    home.deleteSync(recursive: true);
  });

  OtherAccount to([String account = 'journey']) => OtherAccount(
    vm,
    vm: const LimaVm(name: 'work', status: 'Running', folder: '/Users/alice/.lima/work'),
    hostKey: FakeLima.key,
    account: account,
  );
  Future<Trial> answers(Machine machine) async => const Trial(reached: true, words: '');
  Future<Trial> denied(Machine machine) async => const Trial(reached: false, words: 'It let nobody in');

  // This Mac with a VM whose Porelo is in none of the accounts looked at.
  Machines machinesOver(SettingsStore store) {
    mac
      ..vms = {'work': 'Running'}
      ..withPorelo = {'work'}
      ..neverSetUp = {'work'};
    World.lima = mac.lima;
    World.inOtherAccount = (_, command) => command.last == Lima.whetherSetUp
        ? 'set up'
        : command.contains(OtherAccount.letInScript)
        ? 'added'
        : 'out';
    addTearDown(() {
      World.lima = null;
      World.inOtherAccount = (_, _) => '';
      Machine.thisComputersVm = null;
    });
    return Machines(
      Settings(store),
      reach: (_) => FakeBackend(const []),
      tunnels: FakeTunnels(lima: mac.lima),
      lima: mac.lima,
      poreloIsInstalledHere: () => false,
    );
  }

  // Harm: a person's own keys are lost, or a key stays where they said it would not.
  test('one that is let in keeps its own keys and gets one line, also when done twice', () async {
    keys().parent.createSync();
    keys().writeAsStringSync('# mine\nssh-ed25519 AAAAmine me@home');
    await to().use(trying: answers, keep: () async {});
    expect(keys().readAsLinesSync(), ['# mine', 'ssh-ed25519 AAAAmine me@home', startsWith('$key porelo-window-')]);
    await to().use(trying: answers, keep: () async {});
    expect(keys().readAsLinesSync(), hasLength(3));
  });

  test('a sign-in that fails, and one that could not be kept, leave the account as it was', () async {
    Future<void> refused(Future<Trial> Function(Machine) trying, Future<void> Function() keep, String words) =>
        expectLater(
          to().use(trying: trying, keep: keep),
          throwsA(isA<WorkspaceRefused>().having((it) => it.words, 'words', words)),
        );
    const out = "This window's key was taken out of the account again.";
    await refused(denied, () async {}, 'It let nobody in. $out');
    expect(Directory('${home.path}/.ssh').existsSync(), isFalse);
    keys().parent.createSync();
    keys().writeAsStringSync('ssh-ed25519 AAAAmine me@home\n');
    await refused(answers, () async => throw const WorkspaceRefused('Not saved.'), 'Not saved. $out');
    expect(keys().readAsStringSync(), 'ssh-ed25519 AAAAmine me@home\n');
    // A key that was there before is not this window's to take.
    keys().writeAsStringSync('$key by hand\n');
    await refused(denied, () async {}, 'It let nobody in. Nothing was changed.');
    expect(keys().readAsStringSync(), '$key by hand\n');
  });

  test('a connection that breaks once the key is in has it taken out, and says where it stays if that fails', () async {
    vm.breaksAfter.add('let in');
    await expectLater(to().use(trying: answers, keep: () async {}), throwsA(isA<WorkspaceRefused>()));
    expect(keys().readAsStringSync(), isEmpty);
    vm.breaksAfter.add('take out');
    await expectLater(
      to().use(trying: answers, keep: () async {}),
      throwsA(isA<WorkspaceRefused>().having((it) => it.words, 'words', contains('is not known'))),
    );
  });

  // Harm: a person is told that nothing stayed while the command that puts the key in still runs.
  test('a key not seen after a connection that broke before it was in is never called gone', () async {
    vm.breaksBefore.add('let in');
    await expectLater(
      to().use(trying: answers, keep: () async {}),
      throwsA(isA<WorkspaceRefused>().having((it) => it.words, 'words', contains('is not known'))),
    );
  });

  // Harm: a disk that is full in the middle of the line leaves a key that lets in and that nobody finds again.
  test('a line cut short is gone again', () async {
    keys().parent.createSync();
    keys().writeAsStringSync('ssh-ed25519 AAAAmine me@home\n');
    vm.script = (script) => script.replaceFirst(r'echo "$1 $2" >> "$f"', r'{ printf %s "$1" >> "$f"; false; }');
    await expectLater(to().use(trying: answers, keep: () async {}), throwsA(isA<WorkspaceRefused>()));
    expect(keys().readAsStringSync(), 'ssh-ed25519 AAAAmine me@home\n');
  });

  // Harm: a key the person adds in that very moment is lost with this window's.
  test('a line another one adds while the key is taken out stays', () async {
    vm.script = (script) =>
        script.replaceFirst('! cmp -s', r'! echo "ssh-ed25519 AAAAnew me@home" >> "$f" || ! cmp -s');
    await expectLater(
      to().use(trying: denied, keep: () async {}),
      throwsA(isA<WorkspaceRefused>().having((it) => it.words, 'words', contains('is not known'))),
    );
    expect(keys().readAsLinesSync(), contains('ssh-ed25519 AAAAnew me@home'));
    expect(keys().parent.listSync(), hasLength(1), reason: 'nothing written beside it stays');
  });

  // Harm: the key is taken out, and the next change of a preference has the window sign in as that account all the same.
  test('a choice that could not be saved is kept nowhere', () async {
    final store = _FullStore();
    final machines = machinesOver(store);
    addTearDown(machines.dispose);
    await machines.load();
    store.full = true;
    await expectLater(
      machines.useAccount(vm: 'work', account: 'journey'),
      throwsA(isA<WorkspaceRefused>().having((it) => it.words, 'words', contains('could not be saved'))),
    );
    expect(machines.all.where((each) => each.isLima), isEmpty);
    store.full = false;
    await machines.settings.setRefreshSeconds(7);
    expect(jsonEncode(await store.read()), isNot(contains('journey')));
  });

  // Harm: a window that was closed meanwhile goes on connecting, and signing in to the VM.
  test('a window closed while another account takes the place of one watches nothing', () async {
    final store = _FullStore();
    final machines = machinesOver(store);
    await machines.load();
    final first = await machines.useAccount(vm: 'work', account: 'journey');
    expect(machines.watching(first), isNotNull);
    store.meanwhile = machines.dispose;
    try {
      await machines.useAccount(vm: 'work', account: 'bob', instead: first);
    } on WorkspaceRefused {
      // Said to nobody any more.
    }
    expect(store.meanwhile, isNull, reason: 'it was closed in the middle');
    expect(machines.all.where((each) => machines.watching(each) != null), isEmpty);
  });

  // Harm: a key is put into an account that has nothing to do with Porelo.
  test('an account without a set-up Porelo gets no key, and a name that is none reaches no shell', () async {
    vm.has = 'installed';
    await expectLater(
      to().use(trying: answers, keep: () async {}),
      throwsA(
        isA<WorkspaceRefused>().having(
          (it) => it.words,
          'words',
          'Porelo is not set up in the account journey of work. Nothing was changed.',
        ),
      ),
    );
    expect(vm.ran, ['look']);
    for (final name in ['-u', '0', 'a b', r'$(id)', '', 'a;b']) {
      await expectLater(to(name).use(trying: answers, keep: () async {}), throwsA(isA<WorkspaceRefused>()));
    }
    expect(vm.ran, ['look']);
  });

  // Harm: a name that is root's, a service's or Lima's own is worked as.
  test('the VM itself refuses every account that is none of another person', () {
    final bin = Directory('${home.path}/bin')..createSync();
    void program(String name, String body) {
      final file = File('${bin.path}/$name')..writeAsStringSync('#!/bin/sh\n$body\n');
      Process.runSync('chmod', ['755', file.path]);
    }

    program(
      'id',
      r'case "$3" in root) echo 0;; svc) echo 999;; nobody) echo 65534;; lima) echo 1000;; '
          r'journey) echo 1001;; shut) echo 1002;; *) exit 1;; esac',
    );
    program(
      'getent',
      r'case "$3" in shut) echo "shut:x:1002:1002::/home/shut:/usr/sbin/nologin";; *) echo "x:x:1:1::/home/x:/bin/sh";; esac',
    );
    (int, String) run(String account) {
      final line = OtherAccount.asRootFor(account, const ['sh', '-c', r'echo "$SUDO_USER $SUDO_UID"']);
      final ended = Process.runSync(
        '/bin/sh',
        line.sublist(3),
        environment: {'PATH': '${bin.path}:/usr/bin:/bin', 'SUDO_UID': '1000'},
        includeParentEnvironment: false,
      );
      return (ended.exitCode, '${ended.stdout}'.trim());
    }

    expect(run('journey'), (0, 'journey 1001'));
    for (final other in ['root', 'svc', 'nobody', 'lima', 'gone', 'shut']) {
      expect(run(other), (OtherAccount.notAnAccount, ''), reason: other);
    }
  });

  test('the accounts offered are those of a person, without the one Lima signs in with', () async {
    mac
      ..vms = {'work': 'Running'}
      ..accounts = [
        'journey:x:1000:1000::/home/journey:/bin/bash',
        'bob:x:1001:1001::/home/bob:/bin/sh',
        'shut:x:1002:1002::/home/shut:/usr/sbin/nologin',
        '-u:x:1003:1003::/home/u:/bin/sh',
      ];
    expect(await mac.lima.otherAccounts('work'), ['bob', 'journey']);
  });

  test('the account kept names the sockets, the sign-in and what is stored, and one that does not read is refused', () {
    Machine entry(String account) => Machine.lima(name: 'work', vm: 'work', hostKey: FakeLima.key, account: account);
    final machine = entry('journey');
    expect(machine.socketPath, isNot(entry('').socketPath));
    final trust = limaTrust(machine, '/c');
    expect(trust, contains('User=journey'));
    expect(limaTrust(machine, '/c', asLima: true).join(' '), isNot(contains('User=')));
    expect(limaTrust(entry(''), '/c').join(' '), isNot(contains('User=')));
    expect(Machine.fromStored(machine.stored), machine);
    expect(entry('').stored.containsKey('account'), isFalse);
    for (final wrong in <Object>[7, '', '-l', 'a b']) {
      final read = Machine.fromStored({...entry('').stored, 'account': wrong});
      expect(read.whyNotReachableHere, contains('names no account of work'), reason: '$wrong');
    }
  });

  // Harm: an update runs over a VM that answers with another key, or as an account without sudo.
  test("root in the VM of another account is Lima's, over a connection held to the kept key", () {
    final machine = Machine.lima(name: 'work', vm: 'work', hostKey: FakeLima.key, account: 'journey');
    final line = EntryWay.to(machine)!.asRootUnasked(const ['true'])!;
    expect(line, containsAllInOrder(['-F', '/Users/alice/.lima/work/ssh.config', '-o', 'StrictHostKeyChecking=yes']));
    expect(line.join(' '), allOf(contains(machine.limaKnownHosts), isNot(contains('User='))));
    expect(line.last, allOf(startsWith('sudo -n sh -c '), endsWith(' journey true')));
    expect(RootWay.to(machine).way, isNotNull);
    expect(EntryWay.to(machine)!.start(const InstallFeature('messages'))!.last, contains(installationEntry));
  });
}
