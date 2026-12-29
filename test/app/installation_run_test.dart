import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/installation_commands.dart';
import 'package:porelo_frontend/src/app/installation_run.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';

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
    {'task': 'forge lock', 'text': 'Taking the forge lock', 'seconds': 2, 'part': 'forge'},
    {'task': 'forge down', 'text': 'Taking the forge out', 'seconds': 60, 'part': 'forge'},
  ],
};

const _unneeded = {
  'state': 'unneeded',
  'packages': ['podman', 'uidmap', 'ansible-core'],
  'groups': ['porelo-people'],
  'people': ['alice'],
  'msg': "Nothing on this machine needs these parts of Porelo's set-up any more.",
};

const _run = '20261213T080600Z-3f9a1c0b';

const _three = {
  'state': 'plan',
  'steps': [
    {'task': 'one', 'text': 'Doing one', 'seconds': 30, 'part': 'setup'},
    {'task': 'two', 'text': 'Doing two', 'seconds': 60, 'part': 'kvm'},
    {'task': 'three', 'text': 'Doing three', 'seconds': 20, 'part': 'vm-pool'},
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
    await it.run.plan(const RemoveFeature('forge'), kind: InstallationKind.host);
    expect(it.run.phase, InstallationRunPhase.planned);
    await it.run.go(password: 'never-in-argv');
    expect(it.run.phase, InstallationRunPhase.held);
    expect(it.run.held.single.holders.map((each) => each.words), [
      'In use by porelod, account alice (process 42): lends a forge token to one task',
      'In use by python3, account bob (process 51)',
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
    await it.run.plan(const InstallFeature('forge'), kind: InstallationKind.host);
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
    await it.run.plan(const InstallFeature('matrix'), kind: InstallationKind.host);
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
          '{"state": "plan", "steps": [{"part": "matrix", "seconds": 20, "task": "Run the host\'s Matrix homeserver", '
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
              {'task': 'forge', 'text': 'Installing the forge', 'seconds': 120, 'part': 'forge'},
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
    await it.run.plan(const InstallFeature('forge'), kind: InstallationKind.host);
    await it.run.go();
    expect(it.run.phase, InstallationRunPhase.done);
    expect(it.run.notes, ['Waits for another change to end.', 'Took the newest porelo-planner.']);
  });

  // Harm: closing the window loses a run of root that goes on, and nobody sees how it ended.
  test('a run kept from before a restart is followed again from its first line', () async {
    final it = _runOn(_wsl, (entry, index) {
      entry
        ..line({'state': 'run', 'run': '20261213T080600Z-3f9a1c0b'})
        ..line(_three)
        ..line({'task': 'one', 'state': 'started', 'msg': ''})
        ..line({'task': 'one', 'state': 'ok', 'msg': ''})
        ..line({'state': 'step', 'task': 'one', 'result': 'done'})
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
    expect(it.run.steps.first.state, RunStepState.done);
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
    await it.run.plan(const InstallFeature('kvm'), kind: InstallationKind.host);
    expect(it.run.phase, InstallationRunPhase.refused);
    expect(it.run.problem, 'alice is not in group sudo.');
  });

  // Harm: on a server set up as root the person reads sudo's refusal of the account that runs work, and no way on.
  test('where sudo refuses and the login of the setup is not known, it is said where that is named', () async {
    const server = Machine(name: 'build', socketPath: '/unused', host: 'bob@203.0.113.10', remoteSocket: '/run/p.sock');
    Future<String?> refusedOn(Machine machine) async {
      final it = _runOn(machine, (entry, index) {
        if (index == 0) {
          entry
            ..line(_plan)
            ..end(0);
        } else {
          entry
            ..say('bob is not in the sudoers file.\n')
            ..end(1);
        }
      });
      await it.run.plan(const InstallFeature('forge'), kind: InstallationKind.host);
      await it.run.go(password: 'open sesame');
      expect(it.run.phase, InstallationRunPhase.failed);
      return it.run.problem;
    }

    final said = await refusedOn(server);
    expect(said, contains('Add a user… on its page'));
    expect(said, isNot(contains('sudoers')));
    expect(await refusedOn(server.withRootLogin('admin@203.0.113.10')), contains('sudoers'));
  });

  // Harm: ssh's banner stands where the reason of the failure belongs.
  test('a failed step is named with its words and its inner task\'s message', () async {
    final it = _runOn(_wsl, (entry, index) {
      entry
        ..say('** Authorized use only **\n')
        ..line(_three)
        ..line({'task': 'one', 'state': 'started', 'msg': ''})
        ..line({'task': 'Start libvirt', 'state': 'started', 'msg': ''})
        ..line({'task': 'Start libvirt', 'state': 'failed', 'msg': 'no virtualization'})
        ..line({'state': 'step', 'task': 'one', 'result': 'failed'})
        ..line({'state': 'end', 'run': '20261213T080600Z-3f9a1c0b', 'exit': 1})
        ..end(1);
    });
    await it.run.follow('20261213T080600Z-3f9a1c0b');
    expect(it.run.phase, InstallationRunPhase.failed);
    expect(it.run.problem, 'The step "Doing one" failed: no virtualization');
  });

  // Harm: a root action is offered on a plan nobody read.
  test('a plan that names no plan line is no plan, and offers no way to go on', () async {
    final it = _runOn(_wsl, (entry, index) {
      entry
        ..line({'state': 'something-new'})
        ..end(0);
    });
    await it.run.plan(const InstallFeature('forge'), kind: InstallationKind.host);
    expect(it.run.phase, InstallationRunPhase.broken);
    expect(it.run.problem, contains('gave no plan'));
  });

  // Harm: a first install over ssh runs as root without the warning of what the machine becomes.
  test('a plan whose step does not say its part is no plan', () async {
    for (final part in [
      const <String, Object?>{},
      const {'part': ''},
      const {'part': 4},
    ]) {
      final it = _runOn(_wsl, (entry, index) {
        entry
          ..line({
            'state': 'plan',
            'steps': [
              {'task': 'one', 'text': 'Doing one', 'seconds': 5, ...part},
            ],
          })
          ..end(0);
      });
      await it.run.plan(const InstallFeature('forge'), kind: InstallationKind.host);
      expect(it.run.phase, InstallationRunPhase.broken, reason: '$part');
      await it.run.go();
      expect(it.started, hasLength(1), reason: 'nothing runs as root');
    }
  });

  // Harm: a person is offered to take out a set-up that other features, or the host, still need.
  test('only the last removal on a computer of one\'s own asks about the set-up', () async {
    for (final (asked, kind, named, phase) in [
      (const RemoveFeature('forge'), InstallationKind.local, true, InstallationRunPhase.asking),
      (const RemoveFeature('forge'), InstallationKind.local, false, InstallationRunPhase.planned),
      (const RemoveFeature('forge'), InstallationKind.host, true, InstallationRunPhase.planned),
      (
        const RemoveFeature('filter', unsafeConfirmed: true),
        InstallationKind.local,
        true,
        InstallationRunPhase.planned,
      ),
      (const RemoveFeature('gvisor'), InstallationKind.local, true, InstallationRunPhase.planned),
    ]) {
      final it = _runOn(_wsl, (entry, index) {
        entry.line(_plan);
        if (named) entry.line(_unneeded);
        entry.end(0);
      });
      await it.run.plan(asked, kind: kind);
      expect(it.run.phase, phase, reason: '${asked.arguments} $kind, unneeded named: $named');
    }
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
    // The entry refuses a run it has no record of with a failed line alone, before any line of the run.
    final gone = _runOn(_wsl, (entry, index) {
      entry
        ..line({'state': 'failed', 'task': 'installation', 'msg': 'No run named $_run'})
        ..end(1);
    });
    await gone.run.follow(_run);
    expect(gone.run.phase, InstallationRunPhase.failed);
    expect(gone.run.problem, 'No run named $_run');
    expect(gone.kept, [null]);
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
    await held.run.plan(const RemoveFeature('forge'), kind: InstallationKind.host);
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
    await unchecked.run.plan(const RemoveFeature('kvm'), kind: InstallationKind.host);
    await unchecked.run.go();
    expect(unchecked.run.phase, InstallationRunPhase.unchecked);
    expect(unchecked.run.problem, contains("the lock file is not root's"));
  });

  // Harm: the shell's "not found" hides that Porelo's installation is incomplete there.
  test('an entry that is not there says the installation is incomplete, over the shell\'s words', () async {
    final it = _runOn(_wsl, (entry, index) {
      entry
        ..say('sh: /usr/libexec/porelo-host/installation: not found\n')
        ..end(127);
    });
    await it.run.plan(const InstallFeature('forge'), kind: InstallationKind.host);
    expect(it.run.phase, InstallationRunPhase.refused);
    expect(it.run.problem, contains('is incomplete'));
  });

  // Harm: on this computer, where no shell says 127, the person reads a failed program start and not what is missing.
  test('an entry missing on this computer says the installation is incomplete', () async {
    final run = InstallationRun(
      EntryWay.to(Machine.local())!,
      start: (command) async => command.first == installationEntry
          ? throw ProcessException(command.first, command.skip(1).toList(), 'No such file or directory', 2)
          : (EntryProcess(command)
              ..rawLine('porelo-account alice 1000')
              ..end(0)),
    );
    addTearDown(run.dispose);
    await run.plan(const RemoveFeature('forge'), kind: InstallationKind.local);
    expect(run.phase, InstallationRunPhase.refused);
    expect(run.problem, contains('is incomplete'));
  }, skip: Machine.local().isThisComputer ? false : 'this computer runs the entry through no program of its own here');

  // Harm: one byte that is no UTF-8 ends the reading, and the page waits for ever.
  test('a byte that is no UTF-8 does not stop the lines that follow it', () async {
    final it = _runOn(_wsl, (entry, index) {
      entry
        ..raw([0xff, 0xfe, 10])
        ..line(_plan)
        ..end(0);
    });
    await it.run.plan(const InstallFeature('forge'), kind: InstallationKind.host);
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
    final first = it.run.plan(const InstallFeature('forge'), kind: InstallationKind.host);
    await it.run.plan(const InstallFeature('kvm'), kind: InstallationKind.host);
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
    await it.run.plan(const InstallFeature('forge'), kind: InstallationKind.host);
    it.run.drop();
    expect(it.run.phase, InstallationRunPhase.idle);
    expect(it.run.action, isNull);
    await it.run.plan(const InstallFeature('kvm'), kind: InstallationKind.host);
    expect(it.run.phase, InstallationRunPhase.planned);
  });

  // Harm: the entry says why it will not plan, and the person reads only that a step failed.
  test('a plan the entry refuses says the entry\'s own words', () async {
    final it = _runOn(_wsl, (entry, index) {
      entry
        ..rawLine(
          '{"v": 1, "state": "failed", "play": "Installation", "task": "entry", '
          '"msg": "forge is needed by vm-pool: take vm-pool out with it"}',
        )
        ..end(1);
    });
    await it.run.plan(const InstallFeature('matrix'), kind: InstallationKind.host);
    expect(it.run.phase, InstallationRunPhase.failed);
    expect(it.run.problem, 'forge is needed by vm-pool: take vm-pool out with it');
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

  // Harm: an install runs for nobody, or for a wrong account, or a host is handed a person it refuses.
  test('an install names the machine\'s own login where the kind is not host, and a host is asked no login', () async {
    for (final machine in [_wsl, _host]) {
      final it = _runOn(machine, (entry, index) {
        if (index == 0) {
          entry
            ..raw(utf8.encode('Welcome back, mallory\nporelo-account alice 1000\nbye\n'))
            ..end(0);
        } else {
          entry
            ..line(_plan)
            ..end(0);
        }
      });
      await it.run.plan(const InstallFeature('forge'), kind: InstallationKind.minimal);
      expect(it.run.phase, InstallationRunPhase.planned, reason: machine.name);
      expect(it.started, hasLength(2));
      expect(it.started.last.command.join(' '), contains('plan install forge --person alice'));
      expect(it.run.person, 'alice');
    }
    final host = _runOn(_host, (entry, index) {
      entry
        ..line(_plan)
        ..end(0);
    });
    await host.run.plan(const InstallFeature('forge'), kind: InstallationKind.host);
    expect(host.started.single.command.join(' '), isNot(contains('--person')));
  });

  // Harm: reading the login over ssh waits for a prompt nobody sees.
  test('the login is read over ssh without any prompt', () {
    final command = EntryWay.to(_host)!.account()!;
    expect(command.join(' '), contains('-o BatchMode=yes person@alpha.example.org'));
  });

  // Harm: root, or words of a profile, become the person the installation is made for.
  test('a system account, a login that is no plain name and an unread one ask the entry nothing', () async {
    for (final (said, code) in [
      ('porelo-account root 0\n', 0),
      ('porelo-account daemon 999\n', 0),
      ('porelo-account --with-setup 1000\n', 0),
      ('alice\n', 0),
      ('', 0),
      ('porelo-account alice 1000\n', 255),
    ]) {
      final it = _runOn(_host, (entry, index) {
        entry
          ..raw(utf8.encode(said))
          ..end(code);
      });
      await it.run.plan(const InstallFeature('forge'), kind: InstallationKind.local);
      expect(it.run.phase, isIn([InstallationRunPhase.refused, InstallationRunPhase.broken]), reason: said);
      expect(it.run.problem, isNotEmpty);
      expect(it.started, hasLength(1), reason: said);
    }
  });

  // Harm: a second click replaces the plan the person says yes to, and another change runs as root.
  test('a change asked while a login is read, or while another is planned, starts and replaces nothing', () async {
    final it = _runOn(_wsl, (entry, index) {
      entry
        ..raw(utf8.encode('porelo-account alice 1000\n'))
        ..line(_plan)
        ..end(0);
    });
    final first = it.run.plan(const InstallFeature('forge'), kind: InstallationKind.local);
    expect(it.run.busy, isTrue, reason: 'busy from the click on');
    await it.run.plan(const InstallFeature('kvm'), kind: InstallationKind.local);
    await first;
    expect(it.run.phase, InstallationRunPhase.planned);
    await it.run.plan(const RemoveFeature('matrix'), kind: InstallationKind.local);
    expect((it.run.action! as InstallFeature).feature, 'forge');
    expect(it.started, hasLength(2));
  });

  // Harm: the set-up is taken out unasked, kept against the person's yes, or a removal starts before the answer.
  test('a removal after which nothing needs the set-up waits for the answer whether it goes too', () async {
    Future<({InstallationRun run, List<EntryProcess> started, List<String?> kept})> asked(InstallationKind kind) async {
      final it = _runOn(_wsl, (entry, index) {
        entry.line(_plan);
        if (index == 0) entry.line(_unneeded);
        entry.end(0);
      });
      await it.run.plan(const RemoveFeature('matrix'), kind: kind);
      return it;
    }

    final yes = await asked(InstallationKind.local);
    expect(yes.run.phase, InstallationRunPhase.asking);
    expect(yes.run.unneeded!.packages, ['podman', 'uidmap', 'ansible-core']);
    await yes.run.go();
    expect(yes.started, hasLength(1), reason: 'nothing starts before the answer');
    await yes.run.answer(setupToo: true);
    expect(yes.started.last.command, containsAllInOrder(['plan', 'remove', 'matrix', '--with-setup']));
    expect(yes.run.phase, InstallationRunPhase.planned);

    final no = await asked(InstallationKind.local);
    await no.run.answer(setupToo: false);
    expect(no.run.phase, InstallationRunPhase.planned);
    expect(no.started, hasLength(1));
    expect(no.run.action!.arguments, ['remove', 'matrix']);

    // Harm: a host's set-up, which belongs to its people, is offered to be taken out.
    final host = await asked(InstallationKind.host);
    expect(host.run.phase, InstallationRunPhase.planned);
    expect(host.run.unneeded, isNull);
  });

  // Harm: a person is not told that a run changed their group, or is told so of a run that did not.
  test('a followed run tells from its plan whether it touches the set-up', () async {
    for (final part in ['setup', 'matrix']) {
      final it = _runOn(_wsl, (entry, index) {
        entry
          ..line({
            'state': 'plan',
            'steps': [
              {'task': 'one', 'text': 'One', 'seconds': 1, 'part': part},
            ],
          })
          ..line({'state': 'end', 'run': '20261213T080600Z-3f9a1c0b', 'exit': 0})
          ..end(0);
      });
      await it.run.follow('20261213T080600Z-3f9a1c0b');
      expect(it.run.touchesSetup, part == 'setup');
    }
  });

  // Harm: the person says yes without reading what the entry chose, such as the VM pool's size.
  test('what a plan notes is kept with it', () async {
    final it = _runOn(_host, (entry, index) {
      entry
        ..line({'state': 'note', 'msg': 'No size was given for the VM pool: it takes one Ubuntu virtual machine'})
        ..line(_plan)
        ..end(0);
    });
    await it.run.plan(const InstallFeature('vm-pool'), kind: InstallationKind.host);
    expect(it.run.notes, ['No size was given for the VM pool: it takes one Ubuntu virtual machine']);
  });

  group('a followed run', () {
    late EntryProcess entry;
    late DateTime here;
    late InstallationRun run;
    final kept = <String?>[];

    Future<void> follows(List<Map<String, Object?>> lines) async {
      unawaited(run.follow(_run));
      await pumpEventQueue();
      lines.forEach(entry.line);
      await pumpEventQueue();
    }

    setUp(() {
      here = DateTime.utc(2026, 12, 13, 9);
      kept.clear();
      run = InstallationRun(
        EntryWay.to(_wsl)!,
        start: (command) async => entry = EntryProcess(command),
        keep: kept.add,
        now: () => here,
      );
      addTearDown(run.dispose);
    });

    List<RunStepState> states() => [for (final step in run.steps) step.state];

    // Harm: a person believes a step of root's is over while it still works, or cuts off a run that goes on as usual.
    test('says each step as done, running with its time, or to come, by the machine\'s clock', () async {
      // The machine's clock stands an hour behind this one's.
      await follows([
        {'state': 'run', 'run': _run, 'at': '2026-12-13T07:59:00.000Z', 'now': '2026-12-13T08:00:00.000Z'},
        _three,
        {'state': 'started', 'task': 'one', 'msg': '', 'at': '2026-12-13T07:59:10.000Z'},
        {'state': 'step', 'task': 'one', 'result': 'done', 'at': '2026-12-13T07:59:40.000Z'},
        {'state': 'started', 'task': 'two', 'msg': '', 'at': '2026-12-13T07:59:50.000Z'},
        // The task that only includes a role ends before the role's work.
        {'state': 'ok', 'task': 'two', 'msg': '', 'at': '2026-12-13T07:59:50.100Z'},
        {'state': 'started', 'task': 'Install the packages', 'msg': '', 'at': '2026-12-13T07:59:51.000Z'},
        {'state': 'output', 'task': 'two', 'text': 'install podman', 'at': '2026-12-13T07:59:52.000Z'},
        // A task with words of its own that the plan does not name is no step.
        {'state': 'started', 'task': 'other', 'msg': '', 'text': 'Other', 'at': '2026-12-13T07:59:53.000Z'},
      ]);
      expect(states(), [RunStepState.done, RunStepState.running, RunStepState.toCome]);
      expect(run.steps.first.took, 30);
      expect(run.secondsRunning(run.steps[1]), 10);
      expect(run.timeLeft, 'about 2 min left in all', reason: '50 s of this step and 20 s to come');
      here = here.add(const Duration(seconds: 30));
      expect(run.secondsRunning(run.steps[1]), 40);
      expect(run.timeLeft, 'about 40 s left in all');
      here = here.add(const Duration(seconds: 60));
      expect(run.timeLeft, 'about 20 s left after this step', reason: 'an overdue step is said as such');
      expect(run.steps[1].parts.map((part) => (part.text, part.state)), [
        ('Install the packages', RunStepState.running),
        ('install podman', RunStepState.done),
        ('other', RunStepState.running),
      ]);
    });

    // Harm: two clocks that differ make a running time nobody can trust.
    test('says no time where the machine did not give its own', () async {
      await follows([
        {'state': 'run', 'run': _run},
        _three,
        {'state': 'started', 'task': 'one', 'msg': '', 'at': '2026-12-13T07:59:10.000Z'},
      ]);
      expect(run.runningStep!.planned.task, 'one');
      expect(run.secondsRunning(run.runningStep!), isNull);
      expect(run.timeLeft, isNull);
    });

    // Harm: a step that failed is shown as done, or a failure the step got over as its end.
    test('is never done with a failed step, and a failure a step got over is none', () async {
      await follows([
        _three,
        {'state': 'started', 'task': 'one', 'msg': ''},
        {'state': 'failed', 'task': 'Look for a package', 'msg': 'not there'},
        {'state': 'step', 'task': 'one', 'result': 'done'},
        {'state': 'started', 'task': 'two', 'msg': ''},
        {'state': 'failed', 'task': 'Start it', 'msg': 'no room'},
        {'state': 'step', 'task': 'two', 'result': 'failed'},
        {'state': 'end', 'run': _run, 'exit': 0},
      ]);
      entry.end(0);
      await pumpEventQueue();
      expect(states(), [RunStepState.done, RunStepState.failed, RunStepState.toCome]);
      expect(run.steps.first.failure, isNull);
      expect(run.phase, InstallationRunPhase.failed);
      expect(run.problem, 'The step "Doing two" failed: no room');
    });

    // Harm: a run that still goes on as root is forgotten as failed, or a step runs in the window for ever.
    test('that breaks off is kept, and no step of it runs on', () async {
      await follows([
        _three,
        {'state': 'started', 'task': 'one', 'msg': ''},
      ]);
      entry.end(1);
      await pumpEventQueue();
      expect(run.phase, InstallationRunPhase.broken);
      expect(kept, isEmpty);
      expect(states(), [RunStepState.unfinished, RunStepState.toCome, RunStepState.toCome]);
      // Harm: what broke the first follow stands where the second one's failure belongs.
      await follows([
        _three,
        {'state': 'failed', 'task': 'entry', 'msg': 'forge is needed by vm-pool'},
        {'state': 'end', 'run': _run, 'exit': 1},
      ]);
      entry.end(1);
      await pumpEventQueue();
      expect(run.problem, 'forge is needed by vm-pool');
      expect(kept, [null]);
    });

    // Harm: after a restart of the window a person cannot tell which change runs as root.
    test('is titled by its call, with the features installed along', () async {
      for (final (call, title) in [
        (['install', 'vm-pool', '--person', 'forge'], 'Install VM pool, with KVM'),
        (['install', 'matrix', 'forge', 'vm-pool'], 'Install Matrix homeserver, Forge and VM pool, with KVM'),
        (['remove', 'matrix', '--with-setup'], 'Take out Matrix homeserver, with the set-up'),
        (['remove', '--with-setup'], 'Take out the set-up'),
        (['something'], null),
      ]) {
        await follows([
          {'state': 'run', 'run': _run, 'action': call},
          _three,
        ]);
        expect(run.title, title);
        entry.end(0);
        await pumpEventQueue();
      }
    });

    // Harm: a change that failed is said done, and why it failed is gone.
    test('is never done where its last step failed and did not say its end', () async {
      await follows([
        _three,
        {'state': 'started', 'task': 'one', 'msg': ''},
        {'state': 'failed', 'task': 'Start it', 'msg': 'no room'},
        {'state': 'end', 'run': _run, 'exit': 0},
      ]);
      entry.end(0);
      await pumpEventQueue();
      expect(run.phase, InstallationRunPhase.failed);
      expect(run.problem, 'The step "Doing one" failed: no room');
    });

    // Harm: a person looks for a package in a step that never touched it, or reads a task as going that has ended.
    test('keeps each package with its step, and an inner task once, as it ended', () async {
      await follows([
        _three,
        {'state': 'started', 'task': 'one', 'msg': ''},
        {'state': 'started', 'task': 'Install the packages', 'msg': ''},
        {'state': 'changed', 'task': 'Install the packages', 'msg': ''},
        {'state': 'started', 'task': 'Look for a package', 'msg': ''},
        {'state': 'skipped', 'task': 'Look for a package', 'msg': ''},
        {'state': 'step', 'task': 'one', 'result': 'done'},
        {'state': 'output', 'task': 'one', 'text': 'install podman'},
        {'state': 'started', 'task': 'two', 'msg': ''},
        {'state': 'output', 'task': 'one', 'text': 'install passt'},
        {'state': 'output', 'task': 'two', 'text': ' '},
      ]);
      expect(run.steps.first.parts.map((part) => (part.text, part.state)), [
        ('Install the packages', RunStepState.done),
        ('Look for a package', RunStepState.skipped),
        ('install podman', RunStepState.done),
        ('install passt', RunStepState.done),
      ]);
      expect(run.steps[1].parts, isEmpty, reason: 'nothing opens to an empty line');
    });

    // Harm: the zone of this computer makes hours of a running time of seconds.
    test('takes a time without its zone, or of no calendar, for no time', () async {
      for (final (now, at, seconds) in [
        ('2026-12-13T08:00:00.000Z', '2026-12-13T07:59:50.000Z', 10),
        ('2026-12-13T08:00:00.000Z', '2026-12-13T09:59:50.000+02:00', 10),
        ('2026-12-13T08:00:00.000Z', '2026-12-13T07:59:50.000', null),
        ('2026-12-13T08:00:00.000', '2026-12-13T07:59:50.000Z', null),
        ('2026-12-13T08:00:00.000Z', '2026-11-31T07:59:50.000Z', null),
      ]) {
        await follows([
          {'state': 'run', 'run': _run, 'now': now},
          _three,
          {'state': 'started', 'task': 'one', 'msg': '', 'at': at},
        ]);
        expect(run.secondsRunning(run.runningStep!), seconds, reason: '$now, $at');
        entry.end(255);
        await pumpEventQueue();
      }
    });

    // Harm: a second change runs as root over one that still goes on, or a record nobody can read locks the person out.
    test('that may still go on lets no other change be planned until it is left', () async {
      await follows([_three]);
      final followed = entry;
      entry.end(255);
      await pumpEventQueue();
      expect(run.mayGoOn, isTrue);
      final why = run.problem;
      await run
          .plan(const RemoveFeature('forge'), kind: InstallationKind.local)
          .timeout(const Duration(milliseconds: 100), onTimeout: () {});
      expect(entry, same(followed), reason: 'nothing was started');
      expect(run.problem, why);
      expect(run.phase, InstallationRunPhase.broken);
      run.leave();
      expect(kept, [null]);
      expect(run.phase, InstallationRunPhase.idle);

      // A run that went with its machine, or was refused, goes on no more.
      for (final (line, code) in [
        ({'state': 'lost', 'run': _run}, 1),
        ({'state': 'refused', 'msg': 'not yours'}, 77),
      ]) {
        await follows([line]);
        entry.end(code);
        await pumpEventQueue();
        expect(run.mayGoOn, isFalse, reason: '$line');
      }
    });

    // Harm: the box names one change while another runs as root.
    test('is titled by its own call, not by the change asked before it', () async {
      unawaited(run.plan(const RemoveFeature('forge'), kind: InstallationKind.local));
      await pumpEventQueue();
      entry.end(3);
      await pumpEventQueue();
      expect(run.title, 'Take out Forge');
      await follows([
        {
          'state': 'run',
          'run': _run,
          'action': ['install', 'matrix'],
        },
      ]);
      expect(run.title, 'Install Matrix homeserver');
    });
  });

  // Harm: what a machine wrote is taken for an option of the entry.
  test('a run\'s name starts with a letter or a digit, from the machine and from the settings', () async {
    for (final (name, taken) in [(_run, true), ('--help', false), ('..', false), ('_a', false)]) {
      expect(EntryLine.read('{"v": 1, "state": "run", "run": "$name"}'), taken ? isA<RunLine>() : isNull, reason: name);
      final settings = Settings(
        MemorySettingsStore({
          'installationRuns': {'alpha': name},
        }),
      );
      await settings.load();
      expect(settings.installationRun('alpha'), taken ? name : isNull, reason: name);
    }
  });
}
