import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/host_runs.dart';
import 'package:porelo_frontend/src/app/machine_ways.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/root_way.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/take_off.dart';

import '../features/support/world.dart' show FakeBackend;
import '../support/entry_process.dart';
import '../support/kept_host.dart';
import '../support/signed_host.dart';
import '../support/take_off_answers.dart';

const _machine = Machine(
  name: 'build',
  socketPath: '/unused/build.sock',
  host: 'anna@203.0.113.10',
  remoteSocket: '/run/user/1000/porelo/porelod.sock',
);

/// Two accounts of one server, each watched as a machine of its own.
const _serversTwo = [
  Machine(
    name: 'orchard as anna',
    kind: 'host',
    hostProject: 'orchard',
    host: 'anna@203.0.113.9',
    remoteSocket: '/run/user/1001/porelo/porelod.sock',
    socketPath: '/unused/anna.sock',
  ),
  Machine(
    name: 'orchard as ben',
    kind: 'host',
    hostProject: 'orchard',
    host: 'ben@203.0.113.9',
    remoteSocket: '/run/user/1002/porelo/porelod.sock',
    socketPath: '/unused/ben.sock',
  ),
];

String _digest(String line) => '${sha256.convert(utf8.encode(line))}';

void main() {
  late List<String> ran;
  late List<List<Machine>?> forgotten;
  late List<({int code, String prints, String says})> answers;

  setUp(() {
    ran = [];
    forgotten = [];
    answers = [];
  });

  void next(String prints, {int code = 0, String says = ''}) =>
      answers.add((code: code, prints: prints.isEmpty ? '' : '$prints\n', says: says));

  Future<Process> start(List<String> command) async {
    ran.add(command.last);
    final answer = answers.removeAt(0);
    return EntryProcess(command)
      ..raw(utf8.encode(answer.prints))
      ..say(answer.says)
      ..end(answer.code);
  }

  TakeOff takeOff() {
    final run = TakeOff(
      way: RootWay.to(_machine).way!,
      start: start,
      rowsOf: (_) async => const [_machine],
      forget: (rows) async {
        forgotten.add(rows);
        return null;
      },
    );
    addTearDown(run.dispose);
    return run;
  }

  // Harm: something else is taken off than what the person read and agreed to.
  test('it always runs with the digest of the line that is shown, and the machine goes once Porelo is off', () async {
    next(settledAnswer);
    final run = takeOff();
    await run.look();
    expect(run.mayGo, isTrue);
    expect(ran.single, endsWith('/usr/share/porelo/setup/porelo-setup.sh --take-off --show'));
    next('');
    await run.go();
    expect(ran.last, endsWith('--take-off --shown ${_digest(settledAnswer)}'));
    expect(run.step, TakeOffStep.off);
    expect(forgotten, [null]);
  });

  // Harm: a line of data stands where the current step should, and as the reason why it failed.
  test('what the programs there answer each other is not shown as words of the machine', () async {
    for (final code in [0, 5]) {
      next(settledAnswer);
      final run = takeOff();
      await run.look();
      next('', code: code, says: 'Asking the accounts\n$contractsAnswer\n{braces} of a person\n');
      await run.go();
      expect(run.said, ['Asking the accounts', 'Removing Porelo’s services and packages', '{braces} of a person']);
      if (code != 0) {
        expect(run.problem, allOf(contains('{braces} of a person'), isNot(contains('"v":1'))));
      }
    }
  });

  // Harm: the reason stands below everything the machine did before it, where nobody sees it.
  test('a taking off that breaks off says why, and leaves the rest to what the machine said', () async {
    const before =
        '== Porelo in the account agents ==\nremoved   /home/agents/.local/share/porelo\n'
        '== the account agents ==\n   \$ loginctl terminate-user agents\n   \$ userdel --remove agents\n';
    const after =
        'Porelo is only partly taken off; run this again once that is settled.\n'
        'What was added and is still written down in /var/lib/porelo/added.jsonl:\n   {"v":1}\n';
    next(settledAnswer);
    final run = takeOff();
    await run.look();
    next(
      '',
      code: 5,
      says:
          '${before}userdel: error removing directory /home/agents\n'
          'porelo-setup: the account agents cannot be removed\n$after',
    );
    await run.go();
    expect(
      run.problem,
      'Porelo was not taken off to the end: the account agents cannot be removed.\n'
      'userdel: error removing directory /home/agents\n'
      'The machine stays on your list.',
    );
    expect(run.said, contains('removed   /home/agents/.local/share/porelo'));

    // A program that ended without a word of the script: its last lines are the reason.
    next(settledAnswer);
    await run.look();
    next('', code: 1, says: '${before}one\ntwo\nthree\nfour\n');
    await run.go();
    expect(
      run.problem,
      'Porelo was not taken off to the end. It ended with 1.\none\ntwo\nthree\nfour\nThe machine stays on your list.',
    );
  });

  // Harm: on every machine set up before, the person reads an error of a script and does not know what helps.
  test('a Porelo too old to be taken off is said to be updated first, with no word of its script', () async {
    for (final code in [2, 127]) {
      next('', code: code, says: "porelo-setup: unexpected argument '--take-off'\n");
      final run = takeOff();
      await run.look();
      expect(run.step, TakeOffStep.stopped);
      expect(
        run.problem,
        'The Porelo on this machine is too old to be taken off from here: update it there first, then try again.',
      );
    }
  });

  // Harm: on a server set up as root the person is asked for a password nobody has.
  test('a login that may not become root is asked for another one, which is then found', () async {
    final reached = <String>[];
    next('', code: RootWay.wantsALogin);
    final run = TakeOff(
      way: RootWay.to(_machine).way!,
      wayAs: (login) => RootWay.to(_machine.withRootLogin('$login@203.0.113.10')).way,
      start: (command) {
        reached.add(command[command.length - 2]);
        return start(command);
      },
      rowsOf: (_) async => const [_machine],
      forget: (_) async => null,
    );
    addTearDown(run.dispose);
    await run.look();
    expect(run.step, TakeOffStep.login);
    await run.lookAs('-x');
    expect(run.problem, contains('cannot be a login'));
    next('', code: 255, says: 'bob@203.0.113.10: Permission denied (publickey).\n');
    await run.lookAs('bob');
    expect(run.step, TakeOffStep.login);
    expect(run.problem, 'The machine did not let bob in.');
    expect(run.loginFound, isNull);
    next(settledAnswer);
    await run.lookAs('root');
    expect(run.step, TakeOffStep.shown);
    expect(run.loginFound, 'root');
    expect(reached, ['anna@203.0.113.10', 'bob@203.0.113.10', 'root@203.0.113.10']);
  });

  test('the firewall and SSH are undone only where that was chosen', () async {
    next(settledAnswer);
    final run = takeOff();
    await run.look();
    run.undo(too: true);
    next('');
    await run.go();
    expect(ran.last, endsWith('--shown ${_digest(settledAnswer)} --undo firewall --undo ssh'));
  });

  // Harm: commits that stand nowhere else go with the machine.
  test('nothing runs while something blocks', () async {
    next(contractsAnswer);
    final run = takeOff();
    await run.look();
    expect(run.mayGo, isFalse);
    await run.go();
    expect(ran, hasLength(1));
  });

  // Harm: a task that began meanwhile is told as Porelo being off.
  test('blocked meanwhile, exit 7 draws what blocks and the machine stays', () async {
    next(settledAnswer);
    final run = takeOff();
    await run.look();
    run.undo(too: true);
    next(contractsAnswer, code: 7);
    await run.go();
    expect(run.step, TakeOffStep.shown);
    expect(run.shown!.answer.blocks, hasLength(2));
    expect(run.mayGo, isFalse);
    expect(run.problem, contains('nothing was taken off'));
    expect(run.undoes, isFalse);
    expect(forgotten, isEmpty);
  });

  // Harm: the machine changed, and the yes to the old words counts for the new ones.
  test('changed meanwhile, exit 8 draws the new answer as new, asks again and then takes its digest', () async {
    next(settledAnswer);
    final run = takeOff();
    await run.look();
    run.undo(too: true);
    final changed = takeOffAnswer(lost: '{"kind":"vault","account":"anna"}');
    next(changed, code: 8);
    await run.go();
    expect(run.step, TakeOffStep.shown);
    expect(run.answerIsNew, isTrue);
    expect(run.undoes, isFalse);
    expect(ran, hasLength(2), reason: 'the person decides again');
    expect(forgotten, isEmpty);
    next('');
    await run.go();
    expect(ran.last, endsWith('--shown ${_digest(changed)}'));
  });

  // Harm: another change of the machine ends the dialog, or is told as a fault of the machine.
  test('while another run changes the machine, exit 75 says so and it can be tried again', () async {
    next(settledAnswer);
    final run = takeOff();
    await run.look();
    next('', code: 75, says: 'Another run holds the record.\n');
    await run.go();
    expect(run.problem, contains('nothing was changed. Try again later'));
    expect(run.mayGo, isTrue);
    expect(forgotten, isEmpty);
    next('');
    await run.go();
    expect(run.step, TakeOffStep.off);
  });

  for (final code in [2, 5, 137]) {
    // Harm: a run that broke off is told as done, and the machine with half of Porelo is gone from the list.
    test('ended with $code, it says what was printed and the machine stays', () async {
      next(settledAnswer);
      final run = takeOff();
      await run.look();
      next('', code: code, says: 'What is left: podman\n');
      await run.go();
      expect(run.step, TakeOffStep.stopped);
      expect(run.problem, allOf(contains('What is left: podman'), contains('stays on your list')));
      expect(run.mayGo, isFalse);
      expect(forgotten, isEmpty);
    });
  }

  // Harm: words for a person on the other stream spoil the answer, or are taken for it.
  test('the answer is read from standard output alone, whatever is said beside it', () async {
    next(settledAnswer, says: '$contractsAnswer\nReading the record\n');
    final run = takeOff();
    await run.look();
    expect(run.shown!.digest, _digest(settledAnswer));
    expect(run.shown!.answer.blocks, isEmpty);
  });

  for (final printed in ['', 'no answer', settledAnswer.replaceFirst('"v":1', '"v":2')]) {
    test('an answer that cannot be read stops it with a reason: "$printed"', () async {
      next(printed);
      final run = takeOff();
      await run.look();
      expect(run.step, TakeOffStep.stopped);
      expect(run.problem, contains('Nothing was taken off'));
      await run.go();
      expect(ran, hasLength(1));
    });
  }

  // Harm: the one account is asked for and the whole machine is taken off, or the script refuses the two together.
  test('one account alone is asked for in both calls, and undoing is not offered there', () async {
    next(settledAnswer);
    final run = takeOff();
    await run.choose('anna');
    expect(run.mayUndo, isFalse);
    run.undo(too: true);
    next('');
    await run.go();
    expect(ran.first, endsWith('--take-off --show --only-account anna'));
    expect(ran.last, endsWith('--shown ${_digest(settledAnswer)} --only-account anna'));
    expect(forgotten.single, [_machine]);
    // Then the machine, or the next account, is asked for anew.
    next(contractsAnswer);
    await run.choose(null);
    expect(run.step, TakeOffStep.shown);
    expect(run.onlyAccount, isNull);
    expect(ran.last, endsWith('--take-off --show'));
  });

  test('a name that is no account reaches no command line', () async {
    final run = takeOff();
    await run.choose('anna; echo marker');
    expect(run.step, TakeOffStep.stopped);
    expect(ran, isEmpty);
  });

  test('sudo is given the password only where it wants one', () async {
    next('', code: RootWay.wantsPassword);
    final run = takeOff();
    await run.look();
    expect(run.step, TakeOffStep.password);
    next('', code: 1, says: 'sudo: 1 incorrect password attempt\n');
    await run.look(password: 'wrong');
    expect(run.step, TakeOffStep.password);
    expect(run.problem, contains('incorrect password'));
    next(settledAnswer);
    await run.look(password: 'right');
    expect(run.step, TakeOffStep.shown);
    expect(ran.join(), isNot(anyOf(contains('wrong'), contains('right'))));
  });

  group('the lists', () {
    late Settings settings;
    late Machines machines;
    late HostRuns runs;

    setUp(() async {
      settings = Settings(MemorySettingsStore());
      await settings.rememberHostUp('orchard', signedSetup);
      machines = Machines(settings, reach: (_) => FakeBackend(const []), tunnels: RecordingTunnels());
      for (final row in _serversTwo) {
        await machines.add(row);
      }
      runs = HostRuns(machines);
    });
    tearDown(() {
      runs.dispose();
      machines.dispose();
      settings.dispose();
    });

    List<String> rows() => [for (final each in machines.all) each.name];

    // Harm: the removal goes over the window's own connection, which is cut under it, or the window asks the machine
    // again in the midst of it.
    test('while Porelo is taken off, the way there stays and nothing opens the machine again', () async {
      final row = _serversTwo.first;
      final tunnels = machines.tunnels as RecordingTunnels;
      final done = Completer<void>();
      final running = machines.whileTakenOff([row], () => done.future);
      await pumpEventQueue();
      expect(machines.watching(row), isNull);
      expect(tunnels.dropped, isEmpty);
      await machines.keepRootLogin(row, 'root@203.0.113.9');
      expect(machines.watching(machines.all.firstWhere((each) => each.name == row.name)), isNull);
      done.complete();
      await running;
      final now = machines.all.firstWhere((each) => each.name == row.name);
      expect(machines.takingOff(now), isFalse);
      expect(machines.watching(now), isNotNull);
    });

    // Harm: Porelo comes off one account, and this window forgets the server, its setup and everybody else's account.
    test('one account taken off forgets only its row of two on one server', () async {
      final removed = <String>[];
      final lists = TakenOffLists(
        machines: machines,
        hostRuns: runs,
        removeFromOrganization: (host) async {
          removed.add(host);
          return null;
        },
      );
      next(settledAnswer);
      final run = TakeOff(
        way: RootWay.ofServer(signedSetup),
        start: start,
        rowsOf: (account) => rowsOfAccount(
          machines,
          _serversTwo.first,
          account,
          start: (command) async {
            expect(command.last, 'id -un');
            final host = command[command.length - 2];
            return EntryProcess(command)
              ..rawLine(host.split('@').first)
              ..end(0);
          },
        ),
        forget: (rows) => rows == null ? lists.whole(project: 'orchard', hostName: 'orchard') : lists.account(rows),
      );
      addTearDown(run.dispose);
      // Opened from anna's page, for ben.
      await run.choose('ben');
      expect(run.rows, [_serversTwo.last]);
      next('');
      await run.go();
      expect(run.step, TakeOffStep.off);
      expect(rows(), contains('orchard as anna'));
      expect(rows(), isNot(contains('orchard as ben')));
      expect(settings.hostUp('orchard'), isNotNull);
      expect(removed, isEmpty);
    });

    // Harm: another person's account on that machine leaves the list, since this computer's login has the same name.
    test('a row of a socket somebody else forwards stays, since nobody says whose account it is', () async {
      const forwarded = Machine(name: 'orchard forwarded', socketPath: '/unused/forwarded.sock');
      await machines.add(forwarded);
      final ben = _serversTwo.last;
      for (var i = 0; i < 100 && !machines.sameNodeAs(ben).contains(forwarded); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(machines.sameNodeAs(ben), contains(forwarded));
      final found = await rowsOfAccount(
        machines,
        ben,
        'ben',
        // Whatever runs without ssh runs on this computer, whose own login is a ben too.
        start: (command) async => EntryProcess(command)
          ..rawLine(command.contains(_serversTwo.first.host) ? 'anna' : 'ben')
          ..end(0),
      );
      // Every machine here says it is the same node, this computer's own too, whose login is known.
      expect(
        [
          for (final each in found)
            if (!each.isThisComputer) each.name,
        ],
        [ben.name],
      );
    });

    test('the whole server goes with its setup, its entry and every row', () async {
      final removed = <String>[];
      final lists = TakenOffLists(
        machines: machines,
        hostRuns: runs,
        removeFromOrganization: (host) async {
          removed.add(host);
          return null;
        },
      );
      await machines.add(_machine);
      expect(await lists.whole(machine: _serversTwo.first, project: 'orchard', hostName: 'orchard'), isNull);
      expect(rows(), isNot(anyElement(startsWith('orchard'))));
      expect(rows(), contains('build'));
      expect(settings.hostUp('orchard'), isNull);
      expect(removed, ['orchard']);
    });

    for (final (what, remove, said) in <(String, Future<String?> Function(String), String)>[
      ('refused', (_) async => 'the forge did not answer', 'the forge did not answer'),
      ('unanswered', (_) => Completer<String?>().future, 'did not answer in time'),
      ('broken', (_) async => throw Exception('no line'), 'no line'),
    ]) {
      // Harm: Porelo is off, and the person is not told that the organization still lists the machine.
      test('a removal from the organization that is $what is said, and the rows go all the same', () async {
        final lists = TakenOffLists(
          machines: machines,
          hostRuns: runs,
          removeFromOrganization: remove,
          removalLimit: const Duration(milliseconds: 1),
        );
        final left = await lists.whole(machine: _serversTwo.first, project: 'orchard', hostName: 'orchard');
        expect(left, allOf(contains(said), contains("stays on the organization's list")));
        expect(rows(), isNot(anyElement(startsWith('orchard'))));
      });
    }

    // Harm: an organization that never answers keeps the dialog waiting for good, or is given up while it still works.
    test('a removal that never answers is waited for two minutes where no limit is given', () {
      fakeAsync((clock) {
        final lists = TakenOffLists(
          machines: machines,
          hostRuns: runs,
          removeFromOrganization: (_) => Completer<String?>().future,
        );
        String? left;
        unawaited(lists.whole(hostName: 'orchard').then((said) => left = said));
        clock.elapse(const Duration(minutes: 2) - const Duration(seconds: 1));
        expect(left, isNull);
        clock.elapse(const Duration(seconds: 1));
        expect(left, contains('did not answer in time'));
      });
    });

    // Harm: Porelo is off the only machine, and the window shows it for good.
    test('the only machine leaves the list too, and this computer stays on it', () async {
      final only = Settings(MemorySettingsStore());
      final alone = Machines(only, reach: (_) => FakeBackend(const []), tunnels: RecordingTunnels());
      addTearDown(alone.dispose);
      addTearDown(only.dispose);
      await alone.add(_machine);
      for (final each in alone.all.where((each) => each != _machine).toList()) {
        await alone.forget(each);
      }
      final lists = TakenOffLists(machines: alone, hostRuns: runs);
      expect(await lists.whole(machine: _machine), isNull);
      expect(alone.all, isNot(contains(_machine)));
      expect(alone.all, isNotEmpty);
    });
  });
}
