// Lima runs on a Mac alone, and these run its lines through a POSIX shell.
@TestOn('!windows')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/lima.dart' show runLive;
import 'package:porelo_frontend/src/app/lima_setup.dart';
import 'package:yaml/yaml.dart';

import '../support/lima_stand_in.dart';

/// The way to a Porelo in a Lima VM, against a `limactl` that does what it is told.
void main() {
  late Directory home;
  late LimaStandIn mac;
  setUp(() async {
    home = await Directory.systemTemp.createTemp('porelo-lima-');
    mac = LimaStandIn(home.path);
  });
  tearDown(() => home.delete(recursive: true));

  LimaSetup setup() {
    final it = mac.setup();
    addTearDown(it.dispose);
    return it;
  }

  /// A setup whose VM `work` runs and was checked.
  Future<LimaSetup> checked() async {
    mac.status.putIfAbsent('work', () => 'Running');
    final it = setup();
    await it.look();
    it.choose('work');
    await it.check();
    return it;
  }

  /// A setup that set Porelo up in the VM `work`, whose daemon answers since.
  Future<LimaSetup> setUpInWork() async {
    final it = await checked();
    await it.setUp(
      it.setupLines(it.user),
      inATerminal: (_) async {
        mac.daemon = true;
        return 0;
      },
    );
    return it;
  }

  Iterable<String> starts() => mac.ran.where((each) => each.startsWith('start'));

  /// Whether anything was written into the system beside the key's own file.
  bool written() =>
      mac.ran.any((each) => each.contains('dearmor') || each.contains('sources.list') || each.contains('apt'));

  // Harm: a missing part is passed over, and what needs it fails later with words nobody understands.
  test('each missing part stops the checks there, is said, and only it is offered', () async {
    mac.installed = false;
    var it = setup();
    await it.look();
    expect(it.findings.single.check, LimaCheck.installed);
    expect(it.findings.single.passed, isFalse);
    expect(it.offersAVm, isFalse);

    mac.installed = true;
    it = setup();
    await it.look();
    expect(it.offersAVm, isTrue);

    for (final (change, stopsAt, offers) in <(void Function(), LimaCheck, bool)>[
      (() => mac.status['work'] = 'Stopped', LimaCheck.runs, false),
      (() => mac.os = 'PRETTY_NAME="Ubuntu 24.04 LTS"\nID=ubuntu\nVERSION_ID="24.04"\n', LimaCheck.supported, false),
      (() => mac.porelo = false, LimaCheck.porelo, true),
      (() => mac.daemon = false, LimaCheck.daemon, true),
    ]) {
      mac = LimaStandIn(home.path)
        ..porelo = true
        ..daemon = true;
      change();
      it = await checked();
      expect(it.checks.findings.last.check, stopsAt);
      expect(it.checks.findings.last.passed, isFalse);
      expect(it.offersTheSetup, offers, reason: '$stopsAt');
      expect(it.ready, isNull);
      expect(starts(), isEmpty, reason: 'a stopped VM is the person own to start');
    }
  });

  // Harm: Lima that cannot say which VMs there are is taken for one without any, and a VM is made beside the person's.
  test('a list Lima cannot give is no empty list', () async {
    mac.fails = (words: 'list --json', code: 1, said: 'level=fatal msg="broken"');
    final it = setup();
    await it.look();
    expect(it.offersAVm, isFalse);
    expect(it.findings.last.words, contains('broken'));
  });

  // Harm: a VM that did not answer is taken for one without Porelo, and the setup runs over one that is there.
  test('a question the VM did not answer offers no setup', () async {
    mac
      ..porelo = true
      ..fails = (words: 'porelo --version', code: 255, said: 'ssh: connection closed');
    final it = await checked();
    expect(it.offersTheSetup, isFalse);
    expect(it.checks.findings.last.words, contains('connection closed'));
  });

  // Harm: a network that lets a task out is shown as one not looked at yet, or one not looked at yet as shut off.
  test('the network block is told as doctor found it', () async {
    for (final (state, passed) in <(String, bool?)>[('OK', true), ('UNKNOWN', null), ('MISSING', false)]) {
      mac = LimaStandIn(home.path)
        ..porelo = true
        ..network = state;
      final it = await setUpInWork();
      expect(it.network!.passed, passed, reason: state);
      expect(it.ready?.vm, 'work');
    }
  });

  // Harm: a probe that failed is told as one that only waits for the first image, and nobody looks into it.
  test('only a missing task image is told as one to wait for', () async {
    for (final (words, waits) in <(String, bool)>[
      (mac.networkWords, true),
      ('the throwaway task did not start', false),
    ]) {
      mac = LimaStandIn(home.path)
        ..porelo = true
        ..networkWords = words;
      final it = await setUpInWork();
      expect(it.network!.words.contains('first task image'), waits);
      expect(it.network!.words.contains(words), !waits);
    }
  });

  // Harm: the VM has other memory than the person chose, or runs from something they did not see.
  test('the VM is made from the definition given, started, checked, and both lines are recorded', () async {
    final it = setup();
    await it.look();
    await it.make(it.definition(16));
    expect(mac.configs['porelo']!['memory'], '16GiB');
    expect(mac.configs['porelo']!['cpus'], 12);
    expect(starts(), <String>['start porelo']);
    expect(mac.recorded, LimaSetup.makes);
    expect(it.chosen, 'porelo');
    expect(it.offersTheSetup, isTrue);
  });

  // Harm: a VM that was not made is started, or its failure is hidden behind the offer to make one.
  test('a VM that could not be made is not started, and nothing is offered before another look', () async {
    mac.fails = (words: 'create', code: 1, said: 'level=fatal msg="expected digest sha256:7fd0, got sha256:89ab"');
    final it = setup();
    await it.look();
    await it.make(it.definition(16));
    expect(starts(), isEmpty);
    expect(it.stopped, 'limactl create ended with 1. Nothing after it ran.');
    expect(it.said.join('\n'), contains('got sha256:89ab'));
    expect(it.offersAVm, isFalse);
    await it.look();
    expect(it.offersAVm, isTrue);
  });

  // Harm: Lima merges the person's own files into the VM, and an agent in it reads the home, or a script runs as root,
  // that nobody saw in the definition.
  test('a VM with something of the own Lima files in it is neither started nor deleted', () async {
    final config = await Directory('${home.path}/.lima/_config').create(recursive: true);
    for (final (name, key, value, yaml, says) in <(String, String, Object?, String, String)>[
      (
        'default.yaml',
        'mounts',
        <Object?>[
          <String, Object?>{'location': '~/work'},
        ],
        'mounts:\n- location: ~/work\n',
        'the folder ~/work',
      ),
      (
        'override.yaml',
        'portForwards',
        <Object?>[
          <String, Object?>{'guestPort': 8080},
        ],
        'portForwards:\n- guestPort: 8080\n',
        'the port 8080',
      ),
      (
        'override.yaml',
        'images',
        <Object?>[
          <String, Object?>{'location': '/tmp/other.img', 'arch': 'aarch64'},
        ],
        'images:\n- location: /tmp/other.img\n  arch: aarch64\n',
        'the image /tmp/other.img',
      ),
      (
        'default.yaml',
        'provision',
        <Object?>[
          <String, Object?>{'mode': 'system', 'script': 'echo marker'},
        ],
        'provision:\n- mode: system\n  script: echo marker\n',
        'a script that runs in it',
      ),
      (
        'override.yaml',
        'ssh',
        <String, Object?>{'forwardAgent': true},
        'ssh:\n  forwardAgent: true\n',
        'the setting ssh',
      ),
      // Lima names it nowhere a reader of the made VM would look, so the file alone tells.
      ('default.yaml', 'mountType', '9p', 'mountType: 9p\n', 'the setting mountType'),
    ]) {
      final own = File('${config.path}/$name');
      await own.writeAsString(yaml);
      mac = LimaStandIn(home.path)..added = <String, Object?>{key: value};
      final it = setup();
      await it.look();
      await it.make(it.definition(16));
      expect(it.stopped, allOf(contains(own.path), contains(says)));
      expect(starts(), isEmpty, reason: key);
      expect(mac.status['porelo'], 'Stopped');
      expect(mac.ran.where((each) => each.startsWith('delete')), isEmpty);
      expect(await own.readAsString(), yaml);
      await own.delete();
    }
  });

  // Harm: a person who does what the refusal says is refused again, or never comes back to the offer; one who only checks
  // again is told to start the very VM that was refused.
  test('after the steps the refusal names, the VM is made and started', () async {
    final config = await Directory('${home.path}/.lima/_config').create(recursive: true);
    final own = File('${config.path}/default.yaml');
    await own.writeAsString('mounts:\n- location: ~/work\n');
    mac.added = <String, Object?>{
      'mounts': <Object?>[
        <String, Object?>{'location': '~/work'},
      ],
    };
    final it = setup();
    await it.look();
    await it.make(it.definition(16));
    final refusal = it.stopped;
    expect(refusal, contains('take that out of the file, run limactl delete porelo and check again.'));

    await it.look();
    expect(it.stopped, refusal);
    expect(it.makingFailed, isTrue);
    expect(it.offersAVm, isFalse);
    expect(starts(), isEmpty);

    // Lima reads the file anew each time, so with it mended the VM that stands is the one shown.
    await own.writeAsString('');
    mac.added = const <String, Object?>{};
    await it.look();
    expect(it.stopped, isNull);
    expect(it.checks.findings.last.words, contains('limactl start porelo'));
    expect(starts(), isEmpty);
    expect(await mac.live('limactl', const <String>['delete', 'porelo'], onLine: (_) {}), 0);
    await it.look();
    expect(it.offersAVm, isTrue);
    await it.make(it.definition(16));
    expect(it.stopped, isNull);
    expect(mac.status['porelo'], 'Running');
    expect(it.offersTheSetup, isTrue);
  });

  // Harm: a VM nobody could compare with what was shown is told as one to start, or stays refused once it is proven.
  test('a VM whose configuration could not be read is compared at the next look', () async {
    final it = setup();
    await it.look();
    final made = Completer<void>();
    mac.waits = (words: 'create', until: made.future);
    final making = it.make(it.definition(16));
    while (!mac.ran.any((each) => each.startsWith('create'))) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    mac.fails = (words: 'list --json', code: 1, said: 'level=fatal msg="broken"');
    made.complete();
    await making;
    expect(starts(), isEmpty);
    expect(it.stopped, contains('broken'));

    mac.fails = null;
    mac.configs['porelo'] = <String, Object?>{...mac.configs['porelo']!, 'cpus': 1};
    await it.look();
    expect(it.makingFailed, isTrue);
    expect(it.stopped, contains('the setting cpus'));
  });

  // Harm: own files that change nothing of what was shown keep the person from ever making the VM.
  test('own Lima files that add nothing do not stop it', () async {
    final config = await Directory('${home.path}/.lima/_config').create(recursive: true);
    await File('${config.path}/default.yaml').writeAsString('cpus: 4\nmounts: []\nssh:\n  forwardAgent: false\n');
    final it = setup();
    await it.look();
    await it.make(it.definition(16));
    expect(it.stopped, isNull);
    expect(starts(), hasLength(1));
  });

  // Harm: the rule that ignores only ports bound to 0.0.0.0 is taken for closed, while Lima passes on every port of the
  // VM's loopback, a gate's and a broker's among them; or the Mac's own loopback stays open.
  test('a VM whose loopback or whose way to the Mac is open is not the one shown', () async {
    for (final (mustBeZero, hostLoopback, changed) in <(bool, bool, List<String>)>[
      (false, false, <String>[]),
      (true, false, <String>['portForwards']),
      (false, true, <String>['networkOpts']),
    ]) {
      final made = jsonDecode(limaAnswered(mustBeZero: mustBeZero, hostLoopback: hostLoopback)) as Map<String, Object?>;
      final shown = jsonDecode(
        jsonEncode(loadYaml(limaDefinition(image: limaImageArm, cpus: 12, memoryGb: 8, closesTheMacsLoopback: true))),
      ) as Map<String, Object?>;
      expect(notShown(made, shown).keys, changed);
    }
  });

  // Harm: the VM is gone, stopped or another one by the time of the yes, and the lines run as root in what took its name.
  test('the VM is looked at again before the lines run in it', () async {
    final it = setup();
    await it.look();
    await it.make(it.definition(16));
    final config = mac.configs['porelo']!;
    for (final change in <void Function()>[
      () => mac.status.clear(),
      () => mac.status['porelo'] = 'Stopped',
      () => mac.configs['porelo'] = <String, Object?>{
        ...config,
        'mounts': <Object?>[
          <String, Object?>{'location': '/Users/alice'},
        ],
      },
    ]) {
      mac.status['porelo'] = 'Running';
      mac.configs['porelo'] = config;
      change();
      mac.ran.clear();
      await it.setUp(it.setupLines(it.user), inATerminal: (_) async => 0);
      expect(it.stopped, contains('Nothing ran.'));
      expect(mac.ran, <String>['list --json']);
    }
  });

  // Harm: the passphrase of the vault goes over a connection that checked no host key.
  test('without the checked connection nothing asks for a passphrase', () async {
    await expectLater(
      noLimaWayIn('work', const <String>['porelo', 'setup'], (_) async => 0),
      throwsA(isA<Exception>()),
    );
  });

  // Harm: the definition names a protection this Lima does not know, and the person reads it as in place.
  test('only a Lima from 2.3 on is told to close the loopback of the Mac', () async {
    for (final (version, closes) in <(String, bool)>[
      ('2.2.1', false),
      ('1.9.0', false),
      ('2.3.0', true),
      ('3.0.0', true),
    ]) {
      mac.version = version;
      final it = setup();
      await it.look();
      expect(it.definition(16).contains('hostLoopback'), closes, reason: version);
    }
  });

  // Harm: packages signed by somebody else are installed as root, their key hidden behind Porelo's own in the same file.
  test('any other key stops the setup before anything is written, and no terminal opens', () async {
    const other = '0000111122223333444455556666777788889999';
    const grouped = '0000 1111 2222 3333 4444 5555 6666 7777 8888 9999';
    for (final (key, said) in <(String, String)>[
      (keyOf(<String>[other]), 'its fingerprint is $grouped.'),
      (keyOf(<String>[poreloKeyFingerprint, other]), '2 keys'),
      (keyOf(<String>[other, poreloKeyFingerprint]), '2 keys'),
      ('', 'Nothing after it ran.'),
    ]) {
      mac = LimaStandIn(home.path)..key = key;
      final it = await checked();
      var opened = false;
      await it.setUp(
        it.setupLines(it.user),
        inATerminal: (_) async {
          opened = true;
          return 0;
        },
      );
      expect(it.stopped, contains(said));
      expect(written(), isFalse);
      expect(opened, isFalse);
    }
  });

  // Harm: the lines run in another order or as another account than shown, or the setup is said to be done while no
  // Porelo answers.
  test('the lines run as shown, porelo setup last in the terminal, and then the VM is checked again', () async {
    final it = await checked();
    it.agents.addAll(<String>{for (final agent in poreloAgents) agent.package});
    final lines = it.setupLines(it.user, snapshots: true);
    mac.ran.clear();
    await it.setUp(
      lines,
      inATerminal: (line) async {
        expect(line.command, <String>['porelo', 'setup']);
        expect(mac.porelo, isTrue);
        mac.daemon = true;
        return 0;
      },
    );
    expect(mac.ran.where((each) => each.contains(' sudo ')), <String>[
      for (final line in lines)
        if (line.asRoot) 'shell --workdir / work sudo ${line.command.join(' ')}',
    ]);
    expect(
      mac.ran.join('\n'),
      contains('porelo porelo-agent-claude porelo-agent-pi porelo-agent-omp porelo-agent-codex porelo-agent-agy'),
    );
    expect(mac.recorded, <String>[for (final line in lines) line.shown]);
    expect(it.ready?.vm, 'work');
  });

  // Harm: porelo setup runs on a half installed Porelo, or one that was put away passes for done.
  test('a line that fails ends the setup, and a terminal put away is said', () async {
    mac.fails = (words: 'apt-get', code: 100, said: 'E: Could not get lock');
    var it = await checked();
    var opened = 0;
    Future<int?> terminal(SetupLine _) async {
      opened++;
      return null;
    }

    await it.setUp(it.setupLines(it.user), inATerminal: terminal);
    expect(it.stopped, contains('ended with 100'));
    expect(it.said, contains('E: Could not get lock'));
    expect(opened, 0);

    mac.fails = null;
    it = await checked();
    await it.setUp(it.setupLines(it.user), inATerminal: terminal);
    expect(opened, 1);
    expect(it.stopped, contains('put away'));
  });

  // Harm: a dialog put away goes on changing the VM as root, line after line, with nobody watching.
  test('after it is disposed no further line starts', () async {
    mac.status['work'] = 'Running';
    final it = mac.setup();
    await it.look();
    it.choose('work');
    await it.check();
    final fetched = Completer<void>();
    mac.waits = (words: 'curl', until: fetched.future);
    final running = it.setUp(it.setupLines(it.user), inATerminal: (_) async => 0);
    await pumpEventQueue();
    it.dispose();
    fetched.complete();
    await running;
    expect(written(), isFalse);
  });

  // Harm: a person who runs the line themselves starts a VM with a folder of the Mac in it that nobody showed them.
  test('a VM made by the line copied is compared too, whether it runs already or not', () async {
    for (final (state, adds) in <(String, bool)>[
      ('Stopped', true),
      ('Running', true),
      ('Stopped', false),
      ('Running', false),
    ]) {
      mac = LimaStandIn(home.path);
      final it = setup();
      await it.look();
      expect(await it.keepDefinition(it.definition(16)), isTrue);
      await it.look();
      expect(it.offersAVm, isTrue, reason: 'the line did not run yet');
      if (adds) {
        mac.added = <String, Object?>{
          'mounts': <Object?>[
            <String, Object?>{'location': '~/work'},
          ],
        };
      }
      await mac.live('limactl', <String>[
        'create',
        '--name=porelo',
        '--tty=false',
        '${home.path}/Library/Application Support/porelo/lima/porelo.yaml',
      ], onLine: (_) {});
      mac.status['porelo'] = state;
      await it.look();
      expect(it.makingFailed, adds, reason: state);
      expect(it.stopped, adds ? contains('the folder ~/work') : isNull);
      expect(it.chosen, adds ? isNull : 'porelo');
      expect(starts(), isEmpty);
    }
  });

  // Harm: a word a shell takes apart runs as root as another line than the one that was shown.
  test('a line shown is taken by a shell as the words that run', () {
    const words = <String>[r'a b', r'$HOME', "it's", '*', '', 'plain'];
    final shown = const SetupLine(<String>['printf', r'%s\n', ...words], asRoot: false, why: '').shown;
    final ran = Process.runSync('/bin/sh', <String>['-c', shown]);
    expect(const LineSplitter().convert('${ran.stdout}'), words);
  });

  // Harm: the user of the VM checked before, or a name that is more than one word, stands in a line that runs as root.
  test('without a user of this very VM that Porelo takes there is no setup', () async {
    mac
      ..status['other'] = 'Running'
      ..status['odd'] = 'Running'
      ..users['other'] = ''
      ..users['odd'] = 'alice; echo marker';
    final it = await checked();
    expect(it.user, 'alice');
    for (final vm in <String>['other', 'odd']) {
      it.choose(vm);
      await it.check();
      expect(it.user, isEmpty);
      expect(it.offersTheSetup, isFalse);
      expect(it.checks.noUser, isNotNull);
    }
  });

  // Harm: gpg failed halfway through a file it could not read to its end, and what it had said passes for the key.
  test('a key gpg did not read to its end is not taken', () async {
    mac.gpgEnds = 2;
    final it = await checked();
    await it.setUp(it.setupLines(it.user), inATerminal: (_) async => 0);
    expect(it.stopped, isNotNull);
    expect(written(), isFalse);
  });

  // Harm: the dialog waits for ever for a program that hangs, and nobody can do anything in it.
  testWidgets('what only reads is not waited for without end', (tester) async {
    final never = Completer<void>().future;
    mac.waits = (words: 'hw.memsize', until: never);
    var it = setup();
    unawaited(it.look());
    await tester.pump(const Duration(minutes: 10));
    expect(it.busy, isFalse);
    expect(it.macMemoryGb, isNull);

    mac
      ..status['work'] = 'Running'
      ..waits = (words: 'doctor', until: never);
    it = setup();
    unawaited(it.look());
    await tester.pump();
    it.choose('work');
    unawaited(it.check());
    await tester.pump();
    mac.daemon = false;
    mac.porelo = true;
    unawaited(
      it.setUp(
        it.setupLines(it.user).sublist(3),
        inATerminal: (_) async {
          mac.daemon = true;
          return 0;
        },
      ),
    );
    await tester.pump(const Duration(minutes: 10));
    expect(it.ready?.vm, 'work');
    expect(it.network?.passed, isNull);
    expect(it.network?.words, contains('in time'));
  });

  // Harm: an installation that hangs keeps a closed dialog waiting for ever, and goes on into its next line.
  test('a dialog that closes waits for no line any longer', () async {
    mac.status['work'] = 'Running';
    final it = mac.setup();
    await it.look();
    it.choose('work');
    await it.check();
    mac.waits = (words: 'curl', until: Completer<void>().future);
    final running = it.setUp(it.setupLines(it.user), inATerminal: (_) async => 0);
    await pumpEventQueue();
    it.dispose();
    await running.timeout(const Duration(seconds: 5));
    expect(mac.recorded.single, contains('curl'));
    expect(written(), isFalse);
  });

  // Harm: a program left behind by one that ended goes on writing into what the person reads of the next.
  test('after a program ended nothing of what it left behind is told', () async {
    final told = <String>[];
    final code = await runLive('/bin/sh', const <String>['-c', '(sleep 3; echo late) & echo now'], onLine: told.add);
    await Future<void>.delayed(const Duration(seconds: 2));
    expect(code, 0);
    expect(told, <String>['now']);
  });

  // Harm: more memory than there is, or none, brings the whole Mac to a halt or a VM that never starts.
  test('a memory that is none or more than the Mac has is refused', () async {
    final it = setup();
    await it.look();
    for (final typed in <String>['', 'x', '0', '-4', '1.5', '33']) {
      expect(it.memoryRefused(typed), isNotNull, reason: typed);
    }
    expect(it.memoryRefused(' 32 '), isNull);
  });
}
