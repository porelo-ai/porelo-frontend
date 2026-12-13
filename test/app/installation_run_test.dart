import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/installation_commands.dart';
import 'package:porelo_frontend/src/app/installation_run.dart';
import 'package:porelo_frontend/src/app/machines.dart';

import '../support/entry_process.dart';

const _host = Machine(
  name: 'alpha',
  socketPath: '/unused',
  host: 'person@alpha.example.org',
  remoteSocket: '/run/user/1000/porelo/porelod.sock',
  kind: 'host',
  hostProject: 'alpha',
);

const _wsl = Machine(name: 'Ubuntu', socketPath: '', kind: 'wsl', distribution: 'Ubuntu');

/// A run whose every started command the test answers through [answer], in order.
({InstallationRun run, List<EntryProcess> started, List<String?> kept}) _runOn(
  Machine machine,
  void Function(EntryProcess entry, int index) answer,
) {
  final started = <EntryProcess>[];
  final kept = <String?>[];
  final run = InstallationRun(
    EntryWay.to(machine)!,
    start: (command) async {
      final entry = EntryProcess(command);
      started.add(entry);
      scheduleMicrotask(() => answer(entry, started.length - 1));
      return entry;
    },
    keep: kept.add,
  );
  addTearDown(run.dispose);
  return (run: run, started: started, kept: kept);
}

const _plan = {
  'state': 'plan',
  'steps': [
    {'task': 'forge lock', 'text': 'Taking the forge lock', 'seconds': 2},
    {'task': 'forge down', 'text': 'Taking the forge out', 'seconds': 60},
  ],
};

void main() {
  // Harm: a forge's work or a chat is lost because a removal went on while something held the feature.
  test('a removal refused as held shows every holder, removes nothing, and offers no way to go on', () async {
    final it = _runOn(_host, (entry, index) {
      switch (index) {
        case 0:
          entry
            ..line(_plan)
            ..end(0);
        case 1:
          entry
            ..line({'state': 'run', 'run': '20261213T080600Z-3f9a1c0b', 'pid': 4, 'start': 9})
            ..end(0);
        case 2:
          entry
            ..line({'state': 'run', 'run': '20261213T080600Z-3f9a1c0b', 'pid': 4, 'start': 9})
            ..line({
              'state': 'held',
              'feature': 'forge',
              'holders': [
                {'holder': 'porelod', 'user': 'alice', 'pid': 42, 'why': 'lends a forge token to one task'},
                {'holder': null, 'user': 'bob', 'pid': 51, 'comm': 'python3'},
              ],
            })
            ..line({'state': 'end', 'run': '20261213T080600Z-3f9a1c0b', 'exit': 75})
            ..end(75);
      }
    });
    await it.run.plan(const RemoveFeature('forge'));
    expect(it.run.phase, InstallationRunPhase.planned);
    await it.run.go(password: 'never-in-argv');
    expect(it.run.phase, InstallationRunPhase.held);
    expect(it.run.held.single.holders.map((each) => each.words), [
      'porelod (alice): lends a forge token to one task',
      'python3 (bob), process 51: gave no reason',
    ]);
    // Nothing offers to go on: a held run is not planned again by itself, and cannot be started.
    await it.run.go(password: 'never-in-argv');
    expect(it.started, hasLength(3), reason: 'no second start of a held removal');
    expect(it.kept, ['20261213T080600Z-3f9a1c0b', null], reason: 'an ended run is not followed after a restart');
  });

  // Harm: something runs as root before the person saw what it does.
  test('nothing runs as root before the plan was read and the person said yes', () async {
    final it = _runOn(_host, (entry, index) {
      entry
        ..line(_plan)
        ..end(0);
    });
    await it.run.go(password: 'secret');
    expect(it.started, isEmpty, reason: 'no action without its plan');
    await it.run.plan(const InstallFeature('forge'));
    expect(it.started.single.command, isNot(contains('sudo')), reason: 'the plan runs as the account');
    expect(it.started.single.command.join(' '), contains('/usr/libexec/porelo-host/installation plan install forge'));
    expect(it.run.planned.map((step) => step.text), ['Taking the forge lock', 'Taking the forge out']);
    expect(it.started, hasLength(1), reason: 'reading the plan started nothing else');
  });

  // Harm: the administrator's password ends up in a process list, a shell history or a log.
  test('the password goes to standard input once and never into an argument', () async {
    final it = _runOn(_host, (entry, index) {
      if (index == 0) {
        entry
          ..line(_plan)
          ..end(0);
      } else if (index == 1) {
        entry
          ..line({'state': 'run', 'run': '20261213T080600Z-00000001'})
          ..end(0);
      } else {
        entry
          ..line({'state': 'end', 'run': '20261213T080600Z-00000001', 'exit': 0})
          ..end(0);
      }
    });
    await it.run.plan(const InstallFeature('matrix'));
    await it.run.go(password: 'pa ss;word');
    expect(it.run.phase, InstallationRunPhase.done);
    for (final entry in it.started) {
      expect(entry.command.join(' '), isNot(contains('pa ss;word')));
    }
    final start = it.started[1];
    // The far shell gets one line, quoted once for ssh and again for the login shell: the words are read in order.
    expect(start.command.last, matches(RegExp(r"sudo\W+-S\W+-p\W+.*/installation\W+--detach\W+install\W+matrix\W*$")));
    expect(utf8.decode(start.given), 'pa ss;word\n');
    expect(it.started[2].given, isEmpty, reason: 'follow runs as the account and is given nothing');
    expect(it.run.problem, isNull);
  });

  // Harm: a line the entry really sends breaks the reading, and a finished install reads as failed or unfinished.
  test('an install followed as the entry sends it ends done', () async {
    final it = _runOn(_wsl, (entry, index) {
      entry
        ..rawLine('{"v": 1, "state": "run", "run": "20261213T101731Z-f553c3d6", "pid": 10432, "start": 97895}')
        ..rawLine(
          '{"state": "plan", "steps": [{"seconds": 20, "task": "Run the host\'s Matrix homeserver", '
          '"text": "Starting the Matrix homeserver"}], "v": 1}',
        )
        ..rawLine(
          '{"msg": "", "play": "Take features in", "seconds": 20, "state": "started", '
          '"task": "Run the host\'s Matrix homeserver", "text": "Starting the Matrix homeserver", "v": 1}',
        )
        ..rawLine(
          '{"msg": "", "play": "Take features in", "state": "skipped", '
          '"task": "porelo.host.matrix : down | Read whose port is kept", "v": 1}',
        )
        ..rawLine(
          '{"msg": "", "play": "Take features in", "state": "changed", '
          '"task": "Run the host\'s Matrix homeserver", "v": 1}',
        )
        ..rawLine(
          '{"msg": "No version named for porelo-planner: took the newest of the snapshots channel.", '
          '"state": "note", "v": 1}',
        )
        ..rawLine('{"v": 1, "state": "end", "run": "20261213T101731Z-f553c3d6", "exit": 0}')
        ..end(0);
    });
    await it.run.follow('20261213T101731Z-f553c3d6');
    expect(it.run.phase, InstallationRunPhase.done);
    expect(it.run.problem, isNull);
    expect(it.run.planned.single.text, 'Starting the Matrix homeserver');
    expect(it.kept, [null]);
    expect(it.run.notes, ['No version named for porelo-planner: took the newest of the snapshots channel.']);
  });

  // Harm: a note the start gave, such as a change that waits for another, is lost once the run is followed.
  test('a note the start gives stays ahead of the run\'s own', () async {
    final it = _runOn(_wsl, (entry, index) {
      if (index == 0) {
        entry
          ..line({
            'state': 'plan',
            'steps': [
              {'task': 'forge', 'text': 'Installing the forge', 'seconds': 120},
            ],
          })
          ..end(0);
      } else if (index == 1) {
        entry
          ..line({'state': 'note', 'msg': 'Waits for another change to end.'})
          ..line({'state': 'run', 'run': '20261213T101731Z-f553c3d6'})
          ..end(0);
      } else {
        entry
          ..line({'state': 'note', 'msg': 'Took the newest porelo-planner.'})
          ..line({'state': 'note', 'msg': '  '})
          ..line({'state': 'end', 'run': '20261213T101731Z-f553c3d6', 'exit': 0})
          ..end(0);
      }
    });
    await it.run.plan(const InstallFeature('forge'));
    await it.run.go();
    expect(it.run.phase, InstallationRunPhase.done);
    expect(it.run.notes, ['Waits for another change to end.', 'Took the newest porelo-planner.']);
  });

  // Harm: closing the window loses a run of root that goes on, and nobody sees how it ended.
  test('a run kept from before a restart is followed again from its first line', () async {
    final it = _runOn(_wsl, (entry, index) {
      entry
        ..line({'state': 'run', 'run': '20261213T080600Z-3f9a1c0b'})
        ..line({'task': 'matrix', 'state': 'started', 'msg': '', 'text': 'Installing the homeserver', 'seconds': 90})
        ..line({'task': 'matrix', 'state': 'ok', 'msg': '', 'text': 'Installing the homeserver'})
        ..line({'state': 'end', 'run': '20261213T080600Z-3f9a1c0b', 'exit': 0})
        ..end(0);
    });
    await it.run.follow('20261213T080600Z-3f9a1c0b');
    expect(it.started.single.command, [
      'wsl.exe',
      '-d',
      'Ubuntu',
      '--exec',
      '/usr/libexec/porelo-host/installation',
      'follow',
      '20261213T080600Z-3f9a1c0b',
    ]);
    expect(it.run.phase, InstallationRunPhase.done);
    expect(it.run.steps.single.state, 'ok');
    expect(it.kept, [null]);
  });

  test('a run lost with its machine says so and is not followed again', () async {
    final it = _runOn(_wsl, (entry, index) {
      entry
        ..line({'state': 'lost', 'run': '20261213T080600Z-3f9a1c0b'})
        ..end(1);
    });
    await it.run.follow('20261213T080600Z-3f9a1c0b');
    expect(it.run.phase, InstallationRunPhase.broken);
    expect(it.run.problem, contains('restart of Ubuntu'));
    expect(it.kept, [null]);
  });

  // Harm: a person outside group sudo reads a refusal as a broken machine, or is offered an action that cannot run.
  test('the entry refusing the account says only an administrator can change it', () async {
    final it = _runOn(_host, (entry, index) {
      entry
        ..line({'state': 'refused', 'msg': 'alice is not in group sudo.'})
        ..end(77);
    });
    await it.run.plan(const InstallFeature('kvm'));
    expect(it.run.phase, InstallationRunPhase.refused);
    expect(it.run.problem, 'alice is not in group sudo.');
  });

  test('a failed step is named with its words', () async {
    final it = _runOn(_wsl, (entry, index) {
      entry
        ..line({'task': 'kvm', 'state': 'failed', 'msg': 'no virtualization', 'text': 'Installing KVM'})
        ..line({'state': 'end', 'run': '20261213T080600Z-3f9a1c0b', 'exit': 1})
        ..end(1);
    });
    await it.run.follow('20261213T080600Z-3f9a1c0b');
    expect(it.run.phase, InstallationRunPhase.failed);
    expect(it.run.problem, 'The step "Installing KVM" failed: no virtualization');
  });

  // Harm: a root action is offered on a plan nobody read.
  test('a plan that names no plan line is no plan, and offers no way to go on', () async {
    final it = _runOn(_wsl, (entry, index) {
      entry
        ..line({'state': 'something-new'})
        ..end(0);
    });
    await it.run.plan(const InstallFeature('forge'));
    expect(it.run.phase, InstallationRunPhase.broken);
    expect(it.run.problem, contains('gave no plan'));
  });

  // Harm: a run whose end was never read is said done, and forgotten while it still goes on.
  test('following that stops without an end line says so and keeps the run', () async {
    final it = _runOn(_wsl, (entry, index) {
      entry
        ..line({'state': 'run', 'run': '20261213T080600Z-3f9a1c0b'})
        ..end(0);
    });
    await it.run.follow('20261213T080600Z-3f9a1c0b');
    expect(it.run.phase, InstallationRunPhase.broken);
    expect(it.run.problem, contains('before it said how it ended'));
    expect(it.kept, isEmpty, reason: 'the run is followed again at the next start');
  });

  // Harm: a refused or unknown run is followed again at every start of the window, for ever.
  test('a run that ended refused, or that its machine does not know, is followed no more', () async {
    final refused = _runOn(_wsl, (entry, index) {
      entry
        ..line({'state': 'end', 'run': '20261213T080600Z-3f9a1c0b', 'exit': 77})
        ..end(77);
    });
    await refused.run.follow('20261213T080600Z-3f9a1c0b');
    expect(refused.run.phase, InstallationRunPhase.refused);
    expect(refused.kept, [null]);
    final unknown = _runOn(_wsl, (entry, index) => entry.end(64));
    await unknown.run.follow('20261213T080600Z-3f9a1c0b');
    expect(unknown.run.phase, InstallationRunPhase.refused);
    expect(unknown.kept, [null]);
  });

  // Harm: a removal held before it detached is said held with nobody named, or the reason it could not check is lost.
  test('a start refused as held or unchecked before it detached names the holders and the reason', () async {
    final held = _runOn(_wsl, (entry, index) {
      if (index == 0) {
        entry
          ..line(_plan)
          ..end(0);
      } else {
        entry
          ..line({
            'state': 'held',
            'feature': 'forge',
            'holders': [
              {'holder': 'porelod', 'user': 'alice', 'pid': 42, 'why': 'lends a forge token to one task'},
            ],
          })
          ..end(75);
      }
    });
    await held.run.plan(const RemoveFeature('forge'));
    await held.run.go();
    expect(held.run.phase, InstallationRunPhase.held);
    expect(held.run.held.single.holders.single.why, 'lends a forge token to one task');
    final unchecked = _runOn(_wsl, (entry, index) {
      if (index == 0) {
        entry
          ..line(_plan)
          ..end(0);
      } else {
        entry
          ..line({'state': 'unchecked', 'feature': 'kvm', 'msg': 'the lock file is not root\'s'})
          ..end(69);
      }
    });
    await unchecked.run.plan(const RemoveFeature('kvm'));
    await unchecked.run.go();
    expect(unchecked.run.phase, InstallationRunPhase.unchecked);
    expect(unchecked.run.problem, contains("the lock file is not root's"));
  });

  // Harm: the shell's "not found" hides that the package the entry comes with is missing there.
  test('an entry that is not there names the package to install, over the shell\'s words', () async {
    final it = _runOn(_wsl, (entry, index) {
      entry
        ..say('sh: /usr/libexec/porelo-host/installation: not found\n')
        ..end(127);
    });
    await it.run.plan(const InstallFeature('forge'));
    expect(it.run.phase, InstallationRunPhase.refused);
    expect(it.run.problem, contains('porelo-host-collection is not installed'));
  });

  // Harm: one byte that is no UTF-8 ends the reading, and the page waits for ever.
  test('a byte that is no UTF-8 does not stop the lines that follow it', () async {
    final it = _runOn(_wsl, (entry, index) {
      entry
        ..raw([0xff, 0xfe, 10])
        ..line(_plan)
        ..end(0);
    });
    await it.run.plan(const InstallFeature('forge'));
    expect(it.run.phase, InstallationRunPhase.planned);
    expect(it.run.planned, hasLength(2));
  });

  // Harm: two plans run at once on one machine, and the first's process is left behind.
  test('a plan asked while one is read is not started', () async {
    final it = _runOn(_wsl, (entry, index) {
      entry
        ..line(_plan)
        ..end(0);
    });
    final first = it.run.plan(const InstallFeature('forge'));
    await it.run.plan(const InstallFeature('kvm'));
    await first;
    expect(it.started, hasLength(1));
    expect(it.run.action, const InstallFeature('forge'));
  });

  // Harm: a plan the person does not want leaves the machine with no other change to choose.
  test('a plan left with Not now lets another change be asked', () async {
    final it = _runOn(_wsl, (entry, index) {
      entry
        ..line(_plan)
        ..end(0);
    });
    await it.run.plan(const InstallFeature('forge'));
    it.run.drop();
    expect(it.run.phase, InstallationRunPhase.idle);
    expect(it.run.action, isNull);
    await it.run.plan(const InstallFeature('kvm'));
    expect(it.run.phase, InstallationRunPhase.planned);
  });

  // Harm: the entry says why it will not plan, and the person reads only that a step failed.
  test('a plan the entry refuses says the entry\'s own words', () async {
    final it = _runOn(_wsl, (entry, index) {
      entry
        ..rawLine(
          '{"v": 1, "state": "failed", "play": "Installation", "task": "entry", '
          '"msg": "The minimal installation has no features: full --person comes first"}',
        )
        ..end(1);
    });
    await it.run.plan(const InstallFeature('matrix'));
    expect(it.run.phase, InstallationRunPhase.failed);
    expect(it.run.problem, 'The minimal installation has no features: full --person comes first');
  });

  // Harm: a line in a form this window does not know is shown as something porelo never said.
  test('lines of an unknown state or version, and a run name that is no plain word, are skipped', () {
    expect(EntryLine.read('{"v": 1, "state": "something-new"}'), isNull);
    expect(EntryLine.read('{"v": 2, "state": "run", "run": "x"}'), isNull);
    expect(EntryLine.read('{"v": 1, "state": "run", "run": "a; echo marker"}'), isNull);
    expect(EntryLine.read('not json'), isNull);
    expect(EntryLine.read('{"v": 1, "state": "run", "run": "20261213T080600Z-3f9a1c0b"}'), isA<RunLine>());
  });

  test('the ways in: pkexec here, sudo on a host, root of the distribution on WSL; the filter only when confirmed', () {
    if (!Platform.isWindows) {
      final way = EntryWay.to(Machine.local());
      expect(way, isNotNull, reason: 'this computer reaches its own entry');
      expect(way!.start(const InstallFeature('forge')), [
        'pkexec',
        '/usr/libexec/porelo-host/installation',
        '--detach',
        'install',
        'forge',
      ]);
      expect(way.asksPassword, isFalse);
    }
    expect(EntryWay.to(_wsl)!.start(const RemoveFeature('filter')), [
      'wsl.exe',
      '-d',
      'Ubuntu',
      '-u',
      'root',
      '--exec',
      '/usr/libexec/porelo-host/installation',
      '--detach',
      'remove',
      'filter',
    ]);
    expect(const RemoveFeature('filter', unsafeConfirmed: true).arguments, ['remove', 'filter', '--unsafe-confirmed']);
    expect(const RemoveFeature('forge', unsafeConfirmed: true).arguments, ['remove', 'forge']);
    expect(EntryWay.to(_host)!.asksPassword, isTrue);
  });
}
