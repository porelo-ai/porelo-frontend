import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/found_machine.dart';
import 'package:porelo_frontend/src/app/host_keys.dart';
import 'package:porelo_frontend/src/app/machine_look.dart';
import 'package:porelo_frontend/src/app/machine_setup.dart';

import '../support/machine_look_stand_in.dart';

void main() {
  // Harm: a script sent, and a login tried, to somebody who answers in the machine's place.
  test('nothing runs on a machine before its unknown key was compared', () async {
    final there = MachineStandIn(known: false);
    final look = there.look();
    addTearDown(look.dispose);
    await look.look();
    expect((look.asksForTheKey, look.found, look.whyNot), (true, null, 'Compare the key first.'));
    expect(there.ran, isEmpty);
    expect(there.accepted, isEmpty);

    await look.trustTheKey();
    expect(there.accepted, ['rowan@203.0.113.10']);
    expect((look.compared, look.whyNot, look.found?.standing), (true, null, FoundStanding.installable));
  });

  // Harm: a machine that is only looked at gets a file, or a script from somewhere else than this window.
  test('the carried script is sent on standard input and asked only what is there', () async {
    final there = MachineStandIn();
    final look = there.look();
    addTearDown(look.dispose);
    await look.look();
    final asked = there.ran.singleWhere((each) => each.input?.isNotEmpty ?? false);
    expect(
      asked.command,
      containsAllInOrder(['BatchMode=yes', 'StrictHostKeyChecking=yes', '--', 'rowan@203.0.113.10']),
    );
    expect(asked.command.last, allOf(contains('--inspect'), isNot(contains('sudo'))));
    expect(asked.input, MachineStandIn.script);
    expect(look.uid, 1000);
  });

  // Harm: a machine Porelo runs on cannot be added, for want of a script nobody needs there.
  test('a machine with a Porelo is asked by its own script, and needs none from here', () async {
    final there = MachineStandIn(printed: MachineStandIn.answer(accounts: '[{"name":"rowan","vault":true}]'));
    final look = MachineLook(
      login: 'rowan',
      destination: 'rowan@203.0.113.10',
      keys: there,
      run: there.run,
      script: () async => throw const MachineSetupFailed('porelo-host could not be run here.'),
    );
    addTearDown(look.dispose);
    await look.look();
    expect(look.whyNot, isNull);
    expect(look.found?.standing, FoundStanding.runs);
  });

  test('without a carried script a machine without Porelo is not looked at, and the reason stands', () async {
    final there = MachineStandIn();
    final look = MachineLook(
      login: 'rowan',
      destination: 'rowan@203.0.113.10',
      keys: there,
      run: there.run,
      script: () async => throw const MachineSetupFailed('The collection carried here has another digest.'),
    );
    addTearDown(look.dispose);
    await look.look();
    expect(look.whyNot, 'The collection carried here has another digest.');
    expect(there.ran, hasLength(1), reason: 'only its own script was looked for');
  });

  for (final (name, uid, code, err, may, why) in <(String, int, int, String, bool?, Matcher)>[
    ('root', 0, 127, 'sudo: not found', true, isNull),
    ('a login with sudo', 1000, 0, '', true, isNull),
    ('a login whose sudo asks', 1000, 1, 'sudo: a password is required', null, isNull),
    ('a login whose sudo of Ubuntu 26.04 asks', 1000, 1, 'sudo: interactive authentication is required', null, isNull),
    ('a login that cannot run sudo', 1000, 126, 'sh: 1: sudo: Permission denied', false, contains('must be root')),
    ('a login whose sudo says what nobody foresaw', 1000, 1, 'sudo: something new', null, isNull),
    (
      'a login that sudo refuses',
      1000,
      1,
      'Sorry, user rowan may not run sudo on server.',
      false,
      contains('must be root or may use sudo'),
    ),
    (
      'a login that sudo of Ubuntu 26.04 refuses',
      1000,
      1,
      "sudo: I'm sorry rowan. I'm afraid I can't do that",
      false,
      contains('must be root or may use sudo'),
    ),
    ('a login without sudo', 1000, 127, 'sh: 1: sudo: not found', false, contains('must be root or may use sudo')),
  ]) {
    test('what $name may do is told as it is', () async {
      final there = MachineStandIn(uid: uid, sudo: (code, err));
      final look = there.look();
      addTearDown(look.dispose);
      await look.look();
      expect(look.mayInstall, may);
      expect(look.whyNot, why);
    });
  }

  // Harm: Porelo set up over one that runs, or a machine offered on which it cannot run.
  test('only a machine that can take Porelo is gone on with', () async {
    for (final (answer, why) in <(String, Matcher)>[
      (MachineStandIn.answer(accounts: '[{"name":"rowan","vault":true}]'), isNull),
      (MachineStandIn.answer(porelo: true), contains('could not be read')),
      (MachineStandIn.answer(supported: false), contains('cannot be set up on Debian GNU/Linux 13')),
      (MachineStandIn.answer(systemd: false), contains('systemd does not run there')),
      ('Welcome\n', contains('nothing was installed')),
    ]) {
      final look = MachineStandIn(printed: answer).look();
      addTearDown(look.dispose);
      await look.look();
      expect(look.whyNot, why, reason: answer);
    }
  });

  // Harm: on a machine several people work on, whoever has no root there cannot add it at all.
  test('a login that cannot read the others is still added where its own Porelo listens', () async {
    for (final listens in [true, false]) {
      final there = MachineStandIn(
        printed: MachineStandIn.answer(porelo: true),
        sudo: (1, 'sudo: a password is required'),
        listens: listens,
      );
      final look = there.look();
      addTearDown(look.dispose);
      await look.look();
      expect(look.found?.standing, listens ? FoundStanding.runs : FoundStanding.notKnown);
      expect(look.whyNot, listens ? isNull : contains('could not be read'));
    }
  });

  // Harm: a person whose own Porelo runs, but is not listed yet, is asked for root to install it again.
  test('a login whose own Porelo listens is added, whatever the list of accounts says', () async {
    for (final accounts in ['[]', '[{"name":"wren","vault":true}]']) {
      for (final listens in [true, false]) {
        final look = MachineStandIn(
          printed: MachineStandIn.answer(accounts: accounts),
          sudo: (1, "sudo: I'm sorry rowan. I'm afraid I can't do that"),
          listens: listens,
        ).look();
        addTearDown(look.dispose);
        await look.look();
        expect(look.found?.standing, listens ? FoundStanding.runs : FoundStanding.installable, reason: accounts);
        expect(look.whyNot, listens ? isNull : contains('must be root or may use sudo'), reason: accounts);
        expect(
          look.found?.poreloLines.first.words,
          listens ? 'Porelo is installed and runs for the account rowan' : startsWith('Porelo is installed'),
        );
      }
    }
  });

  // Harm: a daemon that was killed is taken for one that runs, and what is missing there is never set up.
  test('a socket counts only while a program listens on it', testOn: 'linux', tags: 'linux', () async {
    final folder = Directory.systemTemp.createTempSync('look-');
    addTearDown(() => folder.deleteSync(recursive: true));
    final there = '${folder.path}/there.sock';
    final leftOver = '${folder.path}/left.sock';
    Future<String> said(String path) async {
      final ran = await Process.run('sh', ['-c', saysWhetherOneListens(path)]);
      expect(ran.exitCode, 0);
      return '${ran.stdout}'.trim();
    }

    final listening = await ServerSocket.bind(InternetAddress(there, type: InternetAddressType.unix), 0);
    addTearDown(listening.close);
    expect(await said(there), 'listens');
    // Under another name it is a socket's file that nobody listens at.
    expect((await Process.run('mv', [there, leftOver])).exitCode, 0);
    expect(await said(leftOver), isEmpty);
    expect(await said(there), isEmpty);
  });

  test('a login that is refused says so, and looking again starts anew', () async {
    final there = MachineStandIn()..refused = 'rowan@203.0.113.10: Permission denied (publickey).';
    final look = there.look();
    addTearDown(look.dispose);
    await look.look();
    expect(look.whyNot, contains('accepted none of the keys'));
    there.refused = null;
    await look.look();
    expect(look.whyNot, isNull);
  });

  test('this computer itself is asked without ssh and without a key', () async {
    final there = MachineStandIn();
    final look = MachineLook(login: 'rowan', keys: there, run: there.run, script: () async => MachineStandIn.script);
    addTearDown(look.dispose);
    await look.look();
    expect(there.checked, isEmpty);
    expect(there.ran.map((each) => each.command.first), everyElement('sh'));
    expect(look.found?.standing, FoundStanding.installable);
  });

  // The real shell, with a script that stands in for the one carried.
  test('the command for the look runs in a plain shell', () async {
    final answer = MachineStandIn.answer();
    final look = MachineLook(
      login: 'rowan',
      keys: MachineStandIn(),
      script: () async => "[ \"\$1\" = --inspect ] && printf '%s\\n' '$answer'\n",
    );
    addTearDown(look.dispose);
    await look.look();
    expect(look.problem, isNull);
    expect(look.found?.answer.system.id, 'debian');
  }, skip: Platform.isWindows ? 'needs a POSIX shell' : false);

  // Harm: a machine that refuses the login while the script is still sent ends the window's look with an error.
  test('a program that ends before it took its input is answered with its exit code', () async {
    final ran = await SshHostKeys.runBounded(['sh', '-c', 'exit 3'], input: 'marker\n' * 200000);
    expect(ran.exitCode, 3);
  }, skip: Platform.isWindows ? 'needs a POSIX shell' : false);
}
