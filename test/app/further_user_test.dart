import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/connection_trial.dart';
import 'package:porelo_frontend/src/app/further_user.dart';
import 'package:porelo_frontend/src/app/identity.dart';
import 'package:porelo_frontend/src/app/machine_ways.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/root_way.dart';
import 'package:porelo_frontend/src/app/settings.dart';

import '../features/support/world.dart' show FakeHostKeys, FakeMachineSetup;
import '../support/entry_process.dart';

const _machine = Machine(
  name: 'build',
  socketPath: '/unused/build.sock',
  host: 'anna@203.0.113.10',
  remoteSocket: '/run/user/1000/porelo/porelod.sock',
);

String _inspected({String id = 'ubuntu', String version = '26.04', List<String> accounts = const ['anna', 'ben']}) =>
    '{"v":1,"system":{"id":"$id","version":"$version","name":"A system","processor":"x86_64"},"supported":true,'
    '"systemd":true,"accounts":[${accounts.map((name) => '{"name":"$name"}').join(',')}]}';

void main() {
  late Directory home;
  late FakeMachineSetup setup;

  /// Everything done, in its order: what ran as root, and each number the server was set up again for.
  late List<String> done;
  late String inspected;
  late bool server;
  late int setupEnds;

  setUp(() {
    home = Directory.systemTemp.createTempSync('further-user');
    setup = FakeMachineSetup(home);
    done = [];
    inspected = _inspected();
    server = true;
    setupEnds = 0;
  });
  tearDown(() => home.deleteSync(recursive: true));

  Future<Process> start(List<String> command) async {
    final line = command.last.split(' porelo ').skip(1).join(' porelo ');
    done.add(line);
    final process = EntryProcess(command);
    if (line.endsWith('--inspect')) {
      process
        ..rawLine(inspected)
        ..end(0);
    } else if (line.contains('test -e ')) {
      process
        ..rawLine(server ? 'yes' : 'no')
        ..end(0);
    } else if (line.endsWith('--show')) {
      process
        ..rawLine('useradd --create-home rowan')
        ..end(0);
    } else {
      process
        ..say('It says why\n')
        ..end(line.contains('--user') ? setupEnds : 0);
    }
    return process;
  }

  FurtherUser further({
    int? people = 5,
    Future<String?> Function(int people)? raise,
    Future<IdentityCard> Function()? card,
  }) {
    final run = FurtherUser(
      machineName: 'build',
      address: _machine.host,
      way: RootWay.to(_machine).way!,
      setup: setup,
      taken: const ['build', 'build box'],
      hostKeys: FakeHostKeys(),
      trying: (_) async => const Trial(reached: true, words: 'It answers.'),
      people: people,
      raise: raise,
      card: card,
      start: start,
    );
    addTearDown(run.dispose);
    return run..ask(user: 'rowan', name: 'build as rowan');
  }

  // Harm: the new account's machine takes the name of a saved host that cannot be read.
  test('the name of a saved machine that cannot be read is refused before anything runs', () async {
    final run = FurtherUser(
      machineName: 'build',
      address: _machine.host,
      way: RootWay.to(_machine).way!,
      setup: setup,
      taken: const ['build'],
      setAside: const ['old box'],
      start: start,
    );
    addTearDown(run.dispose);
    for (final name in ['old box', ' Old-Box ']) {
      run.ask(user: 'rowan', name: name);
      expect(run.problem, 'A saved machine called old box cannot be read. Choose another name.', reason: name);
    }
    await run.add((_) async => true);
    expect(done, isEmpty);
    run.ask(name: 'old box 2');
    expect(run.problem, isNull);
  });

  bool made() => done.any((each) => each.endsWith('--user rowan'));

  // Harm: a user is made with other commands than the person read, or nobody can log in as it.
  test(
    'the setup script runs once more for the user, after its commands were shown, and the account is reached',
    () async {
      final run = further();
      await run.look();
      expect(run.line, '/bin/sh /usr/share/porelo/setup/porelo-setup.sh --user rowan');
      expect(run.preview, ['useradd --create-home rowan']);
      expect(made(), isFalse);
      await run.add((_) async => true);
      expect(run.said, isNot(contains('did not')));
      expect(done, contains(run.line), reason: 'what runs is what was shown');
      expect(run.step, FurtherUserStep.ready);
      expect(run.ready!.host, 'porelo-build-as-rowan');
      expect(run.ready!.remoteSocket, '/run/user/1001/porelo/porelod.sock');
      expect(done.last, startsWith('runuser -l rowan -c '), reason: 'root writes nothing in a folder of the account');
      expect(done.join(), isNot(contains('sshd_config')));
    },
  );

  // Harm: an account is made on the machine that nobody can log in to, and the server is raised for it.
  test('without a card nothing is made, and what is missing is said', () async {
    final raised = <int>[];
    final run = further(
      people: 2,
      raise: (people) async {
        raised.add(people);
        return null;
      },
      card: () async => throw const NoIdentity('there is none'),
    );
    await run.look();
    await run.add((_) async => true);
    expect(made(), isFalse);
    expect(raised, isEmpty);
    expect(run.saidIsBad, isTrue);
    expect(run.said, contains('You have no card on this computer yet'));
  });

  // Harm: on every machine set up before, the person reads an error of a script and does not know what helps.
  test('a Porelo too old to get a user from here is said to be updated first', () async {
    final run = FurtherUser(
      machineName: 'build',
      address: _machine.host,
      way: RootWay.to(_machine).way!,
      setup: setup,
      taken: const ['build'],
      start: (command) async => EntryProcess(command)
        ..say("porelo-setup: unexpected argument '--inspect'\n")
        ..end(2),
    );
    addTearDown(run.dispose);
    run.ask(user: 'rowan', name: 'build as rowan');
    await run.look();
    expect(run.said, contains('too old to get a user from here: update it there first'));
    expect(run.said, isNot(contains('unexpected argument')));
  });

  // Harm: a user cannot be added to a server set up as root, or a password nobody has is asked for.
  test('where the login may not become root, another one is asked for and then used', () async {
    final reached = <String>[];
    final run = FurtherUser(
      machineName: 'build',
      address: _machine.host,
      way: RootWay.to(_machine).way!,
      wayAs: (login) => RootWay.to(_machine.withRootLogin('$login@203.0.113.10')).way,
      setup: setup,
      taken: const ['build'],
      people: 5,
      start: (command) async {
        reached.add(command[command.length - 2]);
        return command.contains(_machine.host) ? (EntryProcess(command)..end(RootWay.wantsALogin)) : start(command);
      },
    );
    addTearDown(run.dispose);
    run.ask(user: 'rowan', name: 'build as rowan');
    await run.look();
    expect((run.wantsLogin, run.wantsPassword, run.preview.isEmpty), (true, false, true));
    expect(run.takeLogin('-x'), isNotNull);
    expect(run.takeLogin('root'), isNull);
    await run.look();
    expect(run.preview, isNotEmpty);
    expect(run.loginFound, 'root');
    expect(reached.toSet(), {_machine.host, 'root@203.0.113.10'});
  });

  // Harm: one account's password is sent through another account's shell, which can read it.
  test('a password goes to the login it was typed for alone', () async {
    final given = <String, List<EntryProcess>>{};
    var letsIn = true;
    final run = FurtherUser(
      machineName: 'build',
      address: _machine.host,
      way: RootWay.to(_machine).way!,
      wayAs: (login) => RootWay.to(_machine.withRootLogin('$login@203.0.113.10')).way,
      setup: setup,
      taken: const ['build'],
      people: 5,
      start: (command) async {
        final process = EntryProcess(command);
        if (!letsIn && command.contains(_machine.host)) {
          return process
            ..say('Permission denied (publickey).\n')
            ..end(255);
        }
        if (!command.last.startsWith('sudo -S')) return process..end(RootWay.wantsPassword);
        (given[command[command.length - 2]] ??= []).add(process);
        return process
          ..rawLine(
            command.last.endsWith('--inspect')
                ? inspected
                : command.last.contains('test -e ')
                ? 'yes'
                : 'useradd --create-home rowan',
          )
          ..end(0);
      },
    );
    addTearDown(run.dispose);
    run.ask(user: 'rowan', name: 'build as rowan');
    await run.look();
    expect(run.wantsPassword, isTrue);
    run.give('open sesame');
    await run.look();
    expect(run.preview, isNotEmpty);
    expect(given.keys, [_machine.host], reason: 'the login it was typed for gets it');
    letsIn = false;
    await run.look();
    expect(run.wantsLogin, isTrue);
    expect(run.takeLogin('ben'), isNull);
    await run.look();
    expect(given.keys, [_machine.host], reason: 'the other login gets no password');
    expect(run.wantsPassword, isTrue, reason: 'its own is asked for');
  });

  // Harm: another person's account gets the key without its setup, beyond the number of people the server holds.
  test('another user after an account was made starts from the beginning', () async {
    final hostKeys = FakeHostKeys()..unknown.add(_machine.host);
    final run = FurtherUser(
      machineName: 'build',
      address: _machine.host,
      way: RootWay.to(_machine).way!,
      setup: setup,
      taken: const ['build'],
      hostKeys: hostKeys,
      people: 3,
      raise: (people) async {
        done.add('raised to $people');
        return null;
      },
      start: start,
    );
    addTearDown(run.dispose);
    run.ask(user: 'rowan', name: 'build as rowan');
    await run.add((_) async => false);
    expect(made(), isTrue);
    expect(run.step, FurtherUserStep.asking);
    inspected = _inspected(accounts: const ['anna', 'ben', 'rowan']);
    done.clear();
    run.ask(user: 'robin', name: 'build as robin');
    await run.add((_) async => true);
    expect(done.first, endsWith('--inspect'));
    expect(run.raisedTo, 4, reason: 'the limit of people is looked at for this user too');
    await run.add((_) async => true);
    expect(done, contains('raised to 4'));
    expect(done.where((each) => each.endsWith('--user robin')), hasLength(1));
    expect(run.step, FurtherUserStep.ready);
  });

  // Harm: the server's memory is shared by a smaller number of people than work there.
  test('beyond the number of people the server is set up again first, and then the account is made', () async {
    final run = further(
      people: 2,
      raise: (people) async {
        done.add('raised to $people');
        return null;
      },
    );
    await run.look();
    expect(run.raisedTo, 3);
    expect(done, isNot(contains('raised to 3')), reason: 'showing changes nothing');
    await run.add((_) async => true);
    expect(done.indexOf('raised to 3'), lessThan(done.indexWhere((each) => each.endsWith('--user rowan'))));
    expect(done, contains('raised to 3'));
    expect(run.step, FurtherUserStep.ready);
  });

  // Harm: a server is set up again, and nobody was told before.
  test('a higher number nobody was told of is said first, and raised only on another yes', () async {
    final run = further(
      people: 2,
      raise: (people) async {
        done.add('raised to $people');
        return null;
      },
    );
    await run.add((_) async => true);
    expect(run.raisedTo, 3);
    expect(done, isNot(contains('raised to 3')));
    expect(made(), isFalse);
    await run.add((_) async => true);
    expect(done, contains('raised to 3'));
    expect(run.step, FurtherUserStep.ready);
  });

  test('without looking first the same account is made, and what was shown for another user is gone', () async {
    final run = further();
    await run.look();
    run.ask(user: 'robin');
    expect(run.preview, isEmpty);
    run.ask(user: 'rowan', name: 'another name');
    await run.add((_) async => true);
    expect(done.where((each) => each == run.line), hasLength(1));
    expect(run.step, FurtherUserStep.ready);
  });

  test('refused the higher number, no account is made and the reason is shown', () async {
    final run = further(people: 2, raise: (_) async => 'people: 4 accounts are there already');
    await run.look();
    await run.add((_) async => true);
    expect(made(), isFalse);
    expect(run.said, contains('people: 4 accounts are there already'));
    expect(run.saidIsBad, isTrue);
    expect(run.step, FurtherUserStep.asking);
  });

  for (final (what, people, words) in [
    ('nothing here can raise the number', 2, 'has to be set up again for 3'),
    ('the number is not known', null, 'does not know that number'),
  ]) {
    test('no account is offered where $what', () async {
      final run = further(people: people);
      await run.look();
      expect(run.step, FurtherUserStep.asking);
      expect(run.said, contains(words));
      await run.add((_) async => true);
      expect(made(), isFalse);
    });
  }

  for (final (what, arrange) in <(String, void Function())>[
    ('another system', () => inspected = _inspected(id: 'debian', version: '13')),
    ('a machine somebody works on', () => server = false),
    ('an account that is there already', () => inspected = _inspected(accounts: const ['anna', 'rowan'])),
  ]) {
    test('no number is raised for $what', () async {
      arrange();
      final run = further(people: null);
      await run.look();
      expect(run.raisedTo, isNull);
      await run.add((_) async => true);
      expect(made(), isTrue);
    });
  }

  test('where the accounts there are not known nothing is done', () async {
    inspected = inspected.replaceFirst(RegExp(r',"accounts":\[.*\]'), '');
    final run = further();
    await run.look();
    expect(run.step, FurtherUserStep.asking);
    expect(run.said, contains('cannot say which accounts'));
  });

  test('a script that failed says so, and nothing connects', () async {
    setupEnds = 5;
    final run = further();
    await run.look();
    await run.add((_) async => true);
    expect(run.ready, isNull);
    expect(run.said, allOf(contains('A check failed'), contains('It says why')));
    expect(setup.asUserRan, isEmpty);
  });

  // Harm: a name breaks out of root's command line, or takes a machine's place on the list.
  test('no command is made of a name that is no user, of root, or of a machine that is there', () async {
    for (final (user, name, why) in [
      ('ro wan; echo marker', 'x', 'small letters'),
      ('root', 'x', 'never runs as root'),
      ('rowan', 'build', 'on your list already'),
      // It would share the other one's forward.
      ('rowan', 'build-box', 'on your list already'),
    ]) {
      final run = further()..ask(user: user, name: name);
      expect(run.problem, contains(why), reason: '$user as $name');
      await run.add((_) async => true);
      expect(run.step, FurtherUserStep.asking);
    }
    expect(done, isEmpty);
  });

  // Harm: the action opens a dialog that can never work there.
  test('where a further user and the drive are offered', () {
    final settings = Settings(MemorySettingsStore());
    addTearDown(settings.dispose);
    expect(whyNoFurtherUser(_machine, settings, null), isNull);
    expect(whyNoDrive(_machine), isNull);
    const forwarded = Machine(name: 'far', socketPath: '/tmp/far.sock');
    expect(whyNoFurtherUser(forwarded, settings, null), contains('somebody else forwards'));
    expect(whyNoDrive(forwarded), isNotNull);
  });
}
