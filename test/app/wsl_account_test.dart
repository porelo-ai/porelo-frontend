import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/connections.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/installation_run.dart';
import 'package:porelo_frontend/src/app/loopback_carrier.dart' show CarrierBudget;
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/pty.dart' show PtyRefused;
import 'package:porelo_frontend/src/app/run_here.dart';
import 'package:porelo_frontend/src/app/run_porelo.dart';
import 'package:porelo_frontend/src/app/session.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/task_view.dart';
import 'package:porelo_frontend/src/app/wsl.dart';

import '../features/support/world.dart';
import '../support/wsl.dart';

/// A Porelo set up in another account of a WSL distribution than the one WSL starts with.
void main() {
  late Desk previous;
  late FakeWsl windows;
  setUp(() {
    previous = desk;
    desk = Desk.of('windows', const {'SystemRoot': r'D:\Windows'});
    windows = FakeWsl();
  });
  tearDown(() {
    desk = previous;
    Machine.thisComputersDistribution = null;
    Machine.thisComputersAccount = '';
  });

  const chosen = Machine(name: 'Ubuntu', socketPath: '', kind: 'wsl', distribution: 'Ubuntu', account: 'journey');
  const stored = {'name': 'Ubuntu', 'kind': 'wsl', 'distribution': 'Ubuntu', 'account': 'journey'};

  ({Machines machines, MemorySettingsStore store}) listOf(List<Map<String, Object?>> entries, {FakeBackend? answers}) {
    final store = MemorySettingsStore({'form': settingsForm, if (entries.isNotEmpty) 'machines': entries});
    final machines = Machines(
      Settings(store),
      reach: (machine) =>
          machine.distribution.isEmpty ? Machines.overSocket(machine) : answers ?? FakeBackend(const []),
      tunnels: FakeTunnels(),
      wsl: windows.wsl,
    );
    addTearDown(machines.dispose);
    return (machines: machines, store: store);
  }

  // Harm: a command the person means for their own Porelo runs as root, on another vault and other tasks.
  test('everything run in the distribution runs as the account chosen', () async {
    Machine.thisComputersDistribution = 'Ubuntu';
    Machine.thisComputersAccount = 'journey';
    final terminal = Session(
      machine: chosen,
      task: 'fix',
      open: (_, _, {columns = 80, rows = 24, echo = true}) => throw const PtyRefused('none'),
    );
    addTearDown(terminal.dispose);
    final commands = {
      'the daemon': chosen.relayOn(windows: true, environment: const {})!.command,
      'a command': onTheMachine(chosen, const ['porelo', 'info'], terminal: false)!,
      'a line': onTheMachineAsWritten(chosen, 'porelo info')!,
      "a task's screen": viewCommand(chosen, 'fix', 'mark')!,
      "a task's terminal": terminal.command,
      'Porelo here': await poreloCommandHere(
        const ['porelo', 'info'],
        run: (_, _, {inDirectory, environment = const {}, input, encoding = systemEncoding}) async =>
            (code: 0, out: '', err: ''),
        whyNotNow: (_) async => null,
      ),
    };
    for (final MapEntry(:key, :value) in commands.entries) {
      expect(value.take(6), ['wsl.exe', '-d', 'Ubuntu', '-u', 'journey', '--exec'], reason: key);
    }
    expect(EntryWay.to(chosen)!.asRootUnasked(const ['id']), containsAllInOrder(['-u', 'root', '--exec', 'id']));
  });

  group('the look for this computer', () {
    // Harm: a person with a second, stopped distribution never learns that their Porelo is in another account.
    test('a stopped one beside it does not hide a Porelo in another account, and is not asked', () async {
      windows.distributions = {'Ubuntu': true, 'Old': false};
      final look = await windows.wsl.lookForPorelo();
      expect(look.setUp, isNull);
      expect(look.elsewhere, [(vm: 'Ubuntu', account: 'root')]);
      expect(windows.inside.map((each) => each.distribution).toSet(), {'Ubuntu'});
      expect(windows.distributions['Old'], isFalse, reason: 'a question would start it');
    });

    // Harm: a running distribution that is busy is taken for a stopped one, and its Porelo is gone from the window.
    test('a running one that gives no answer is this computer, also where WSL then does not say what runs', () async {
      windows.distributions = {'Ubuntu': true, 'Busy': true};
      var silent = false;
      final wsl = Wsl(
        run: (arguments) async {
          final inBusy = arguments.contains('Busy');
          if (inBusy) silent = true;
          return inBusy || silent ? (code: 1, printed: const <int>[]) : await windows.run(arguments);
        },
      );
      expect((await wsl.lookForPorelo()).setUp, 'Busy');
    });

    // Harm: a person who stopped their distribution is asked for an account in one they never use.
    test('a stopped default one is this computer all the same', () async {
      windows.distributions = {'Mine': false, 'Ubuntu': true};
      final look = await windows.wsl.lookForPorelo();
      expect(look.setUp, 'Mine');
      expect(look.elsewhere, isEmpty);
    });

    test('names a Porelo not set up for the account WSL starts with, and looks into no other', () async {
      final machines = listOf(const []).machines;
      await machines.load();
      expect(machines.porelosElsewhere, [(vm: 'Ubuntu', account: 'root')]);
      expect(machines.lacksPorelo(machines.all.single), isTrue);
      expect(windows.lookedInto, ['root']);
    });

    // Harm: the choice is lost at the next start, and the window shows another Porelo, or none.
    test('leaves the account a person chose, whatever else it finds', () async {
      windows
        ..distributions = {'Debian': true, 'Ubuntu': true}
        ..porelo = {'root': 'set up'};
      final machines = listOf(const [stored]).machines;
      await machines.load();
      final here = machines.all.singleWhere((each) => each.isAlwaysListed);
      expect((here.distribution, here.account), ('Ubuntu', 'journey'));
      expect(Machine.thisComputersAccount, 'journey');
    });

    // Harm: the distribution found takes the name of a saved host that cannot be read, which nobody was asked about.
    test('names a distribution it finds otherwise than a saved machine that cannot be read', () async {
      windows.porelo = {'root': 'set up'};
      const unreadable = {
        'name': 'ubuntu',
        'host': 'build',
        'hostCard': {'name': 'build', 'login': 'porelo_alice'},
      };
      final machines = listOf(const [unreadable]).machines;
      await machines.load();
      expect(machines.all.map((each) => (each.name, each.distribution)), [('WSL Ubuntu', 'Ubuntu')]);
      expect(machines.current.name, 'WSL Ubuntu');
    });

    // Harm: a person chooses an account in their second distribution, and from the next start all work goes there.
    test('stays with the first distribution where an account was chosen for another one', () async {
      windows
        ..distributions = {'Ubuntu': true, 'Debian': true}
        ..porelo = {'root': 'set up'};
      final machines = listOf(const [
        {'name': 'Ubuntu', 'kind': 'wsl', 'distribution': 'Ubuntu'},
        {'name': 'Debian', 'kind': 'wsl', 'distribution': 'Debian', 'account': 'journey'},
      ]).machines;
      await machines.load();
      expect(machines.all.singleWhere((each) => each.isAlwaysListed).distribution, 'Ubuntu');
      expect(Machine.thisComputersAccount, isEmpty);
    });

    // Harm: an entry that does not read is taken for none, so everything runs as root.
    test('an account that does not read is refused, never taken for none', () {
      for (final written in [7, '', '-x', 'a b']) {
        final read = Machine.fromStored({...stored, 'account': written});
        expect(read.whyNotReachableOn(windows: true), contains('names no account of Ubuntu'), reason: '$written');
      }
      expect(Machine.fromStored(stored).stored, containsPair('account', 'journey'));
    });
  });

  group('the account chosen', () {
    test('is this computer from then on, and is kept', () async {
      final (:machines, :store) = listOf(const []);
      await machines.load();
      final kept = await machines.useAccount(vm: 'Ubuntu', account: 'journey');
      expect(machines.all, [kept]);
      expect(kept.isAlwaysListed, isTrue);
      expect(windows.lookedInto, ['root', 'journey']);
      expect((await Settings(store).machines()).single, kept);
    });

    test('is refused where it is no account of a person there, or has no Porelo set up', () async {
      windows
        ..accounts = {'journey': 1000, 'bob': 1001}
        ..porelo = {'root': 'installed', 'bob': 'installed'};
      final machines = listOf(const []).machines;
      await machines.load();
      for (final (account, why) in [
        ('root', 'no account'),
        ('daemon', 'no account'),
        ('gone', 'no account'),
        ('bob', 'not set up'),
        ('journey', 'did not answer'),
      ]) {
        await expectLater(
          machines.useAccount(vm: 'Ubuntu', account: account),
          throwsA(
            isA<WorkspaceRefused>().having(
              (each) => each.words,
              'words',
              allOf(contains(why), contains('Nothing was')),
            ),
          ),
          reason: account,
        );
      }
      expect(machines.lacksPorelo(machines.all.single), isTrue);
      expect(windows.lookedInto, isNot(contains('gone')));
    });

    // Harm: a person with two distributions cannot have their Porelo in the second one's account, or it takes the place
    // of the first.
    test('is added beside the distribution that is this computer, which stays it at the next start', () async {
      windows
        ..distributions = {'Ubuntu': true, 'Debian': true}
        ..porelo = {'root': 'set up', 'journey': 'set up'};
      final (:machines, :store) = listOf(const []);
      await machines.load();
      final added = await machines.addInAccount(name: 'Mine', distribution: 'Debian', account: 'journey');
      expect(Machine.thisComputersDistribution, 'Ubuntu');
      // What the window does with every machine the wizard answers.
      await machines.add(added);
      expect(machines.all.last, same(added));
      final again = Machines(
        Settings(store),
        reach: (_) => FakeBackend(const []),
        tunnels: FakeTunnels(),
        wsl: windows.wsl,
      );
      addTearDown(again.dispose);
      await again.load();
      for (final list in [machines, again]) {
        expect(list.all.map((each) => (each.distribution, each.account)), [('Ubuntu', ''), ('Debian', 'journey')]);
        expect(list.all.singleWhere((each) => each.isAlwaysListed).distribution, 'Ubuntu');
      }
      await expectLater(
        machines.addInAccount(name: 'Twice', distribution: 'Debian', account: 'journey'),
        throwsA(isA<WorkspaceRefused>()),
      );
    });

    // Harm: the machine a person chose the account of is dropped without a word, for the name of an empty entry.
    test('is added under the name of the entry that stands for no distribution', () async {
      windows.porelo = {'root': 'installed', 'journey': 'set up'};
      final machines = listOf(const []).machines;
      await machines.load();
      final standIn = machines.all.single;
      expect(standIn.distribution, isEmpty);
      final added = await machines.addInAccount(name: standIn.name, distribution: 'Ubuntu', account: 'journey');
      expect(machines.all, [added]);
      expect((added.isAlwaysListed, Machine.thisComputersAccount), (true, 'journey'));
    });

    // Harm: the machine a person added is gone without a word.
    test('a distribution added as the entry that stands for none takes its place, and is kept', () async {
      windows.porelo = {'root': 'installed'};
      final (:machines, :store) = listOf(const []);
      await machines.load();
      final standIn = machines.all.single;
      expect(standIn.distribution, isEmpty);
      final added = Machine(name: standIn.name, socketPath: '', kind: 'wsl', distribution: 'Ubuntu');
      await machines.add(added);
      expect(machines.all, [added]);
      expect(machines.current, added);
      expect(machines.watching(added), isNotNull);
      final again = listOf([
        for (final each in (await store.read())['machines']! as List) (each as Map).cast<String, Object?>(),
      ]).machines;
      await again.load();
      expect(again.all, [added]);
      expect(again.all.single.isHere, isTrue);
    });

    // Harm: the account works until the window closes, and is gone at the next start without a word.
    test('is not added where the list cannot be saved', () async {
      windows
        ..distributions = {'Ubuntu': true, 'Debian': true}
        ..porelo = {'root': 'set up', 'journey': 'set up'};
      final machines = Machines(
        Settings(_LosesWrites({'form': settingsForm})),
        reach: (_) => FakeBackend(const []),
        tunnels: FakeTunnels(),
        wsl: windows.wsl,
      );
      addTearDown(machines.dispose);
      await machines.load();
      await expectLater(
        machines.addInAccount(name: 'Mine', distribution: 'Debian', account: 'journey'),
        throwsA(isA<WorkspaceRefused>()),
      );
      expect(machines.all.map((each) => each.distribution), ['Ubuntu']);
    });

    // Harm: WSL's default was changed once, and the next start takes the other distribution for this computer.
    test('leaves this computer the one it was, wherever it stood in the list', () async {
      for (final chosen in const ['Ubuntu', 'Debian']) {
        windows
          ..distributions = {'Debian': true, 'Ubuntu': true}
          ..porelo = {'root': 'set up', 'journey': 'set up'};
        final (:machines, :store) = listOf(const [
          {'name': 'Ubuntu', 'kind': 'wsl', 'distribution': 'Ubuntu'},
          {'name': 'Debian', 'kind': 'wsl', 'distribution': 'Debian'},
        ]);
        await machines.load();
        expect(Machine.thisComputersDistribution, 'Debian');
        await machines.useAccount(
          vm: chosen,
          account: 'journey',
          instead: machines.all.singleWhere((each) => each.distribution == chosen),
        );
        final again = listOf([
          for (final each in (await store.read())['machines']! as List) (each as Map).cast<String, Object?>(),
        ]).machines;
        await again.load();
        expect(Machine.thisComputersDistribution, 'Debian', reason: 'an account of $chosen was chosen');
        // WSL's default is another one again.
        if (chosen == 'Debian') {
          windows.distributions = {'Ubuntu': true, 'Debian': true};
          await again.load();
          expect(Machine.thisComputersDistribution, 'Debian');
        }
      }
    });

    // Harm: a distribution the person just stopped is started again by the next question.
    test('is not looked at in a distribution stopped meanwhile', () async {
      final machines = listOf(const []).machines;
      await machines.load();
      windows
        ..inside.clear()
        ..onAccountsRead = () => windows.distributions = {'Ubuntu': false};
      await expectLater(machines.useAccount(vm: 'Ubuntu', account: 'journey'), throwsA(isA<WorkspaceRefused>()));
      expect(windows.lookedInto, isEmpty);
      expect(windows.distributions, {'Ubuntu': false});
    });

    // Harm: the window works on with a machine that is gone at the next start.
    test('is not taken where the list cannot be saved, and what stood there is back', () async {
      for (final entries in [
        const <Map<String, Object?>>[],
        const [stored],
      ]) {
        final machines = Machines(
          Settings(_LosesWrites({'form': settingsForm, if (entries.isNotEmpty) 'machines': entries})),
          reach: (machine) => machine.distribution.isEmpty ? Machines.overSocket(machine) : FakeBackend(const <Task>[]),
          tunnels: FakeTunnels(),
          wsl: windows.wsl,
        );
        addTearDown(machines.dispose);
        await machines.load();
        final before = machines.all.single;
        await expectLater(
          entries.isEmpty
              ? machines.useAccount(vm: 'Ubuntu', account: 'journey')
              : machines.add(const Machine(name: 'Ubuntu', socketPath: '', kind: 'wsl', distribution: 'Ubuntu')),
          throwsA(isA<WorkspaceRefused>()),
        );
        expect(machines.all.single, before);
        expect(Machine.thisComputersAccount, before.account);
        expect(machines.watching(machines.all.single), isNotNull);
      }
    });

    // Harm: a new Porelo is set up, and this window goes on asking for the account that is gone.
    test('gives way to a new Porelo set up in the account WSL starts with', () async {
      final machines = listOf(const [stored]).machines;
      await machines.load();
      await machines.add(const Machine(name: 'Ubuntu', socketPath: '', kind: 'wsl', distribution: 'Ubuntu'));
      expect(machines.all.single.account, isEmpty);
      expect(Machine.thisComputersAccount, isEmpty);
    });
  });

  group('why nothing answers', () {
    Future<Object> ended(Machine machine, {int code = 69}) async {
      final backend = Machines.backendOn(
        machine,
        windows: true,
        environment: const {},
        budget: CarrierBudget.window,
        wsl: windows.wsl,
        startRelay: (_, _) => Process.start('sh', ['-c', 'echo "porelo: no daemon socket" >&2; exit $code']),
      );
      try {
        await PoreloClient.connect(backend);
      } on Object catch (failed) {
        return failed;
      }
      return 'answered';
    }

    const plain = Machine(name: 'Ubuntu', socketPath: '', kind: 'wsl', distribution: 'Ubuntu');

    test('is that Porelo is not set up in the account WSL starts with', () async {
      final told = await ended(plain);
      expect(told, isA<NotNow>().having((each) => (each.neverSetUp, each.otherAccount), 'both', (true, true)));
      expect('$told', allOf(contains('the account root'), isNot(contains('set up a new one in root'))));
    });

    test('is that the account chosen is gone, or has none any more', () async {
      windows.porelo['journey'] = 'installed';
      expect(await ended(chosen), isA<NotNow>().having((each) => each.otherAccount, 'another', isTrue));
      windows
        ..porelo.remove('journey')
        ..accounts.remove('journey');
      expect(await ended(chosen, code: 1), isA<NotNow>().having((each) => each.otherAccount, 'another', isTrue));
    });

    test('stays in the relay\'s words where Porelo is set up or its account does not say', () async {
      expect(await ended(chosen), isA<RelayDisconnected>());
      windows.porelo.remove('journey');
      expect(await ended(chosen), isA<RelayDisconnected>());
      // Also where the account is the one WSL starts with by now.
      windows.ownUser = 'journey';
      expect(await ended(chosen), isA<RelayDisconnected>());
    });

    // Harm: a distribution the person just stopped is started again by the question why it no longer answers.
    test('is asked of no distribution that does not run', () async {
      windows.distributions = {'Ubuntu': false};
      expect(await windows.wsl.whyNoPorelo('Ubuntu', account: 'journey'), isNull);
      expect(windows.inside, isEmpty);
    });
  });
}

/// A disk that takes no write and says nothing of it.
class _LosesWrites extends MemorySettingsStore {
  _LosesWrites(super.initial);

  @override
  Future<void> write(Map<String, Object?> values) async {}
}
