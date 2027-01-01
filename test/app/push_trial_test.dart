import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/push_trial.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/tell_words.dart';

import '../support/said.dart' as answers;

/// A waiting push's trial: what is started, what is typed into its shell and which answers are taken.
void main() {
  const reviewed = '9a3c1f2e4b5d6a7c8e9f0a1b2c3d4e5f6a7b8c9d';
  const other = 'b7e21d40c9b7e21d40c9b7e21d40c9b7e21d40c9';
  const push = PendingPush(name: 'migrate', commit: reviewed, subject: 'Round', waiting: '', at: '');

  // The harm: a trial of another commit than the one reviewed, or one with an agent and its rights; or a task named
  // after the project started in another project, as porelo reads its one positional as the task's name.
  test('the start is pinned to the reviewed commit, without an agent, in the project named by its option', () {
    expect(trialStart('checkout', push, reviewed), <String>[
      'porelo',
      'task',
      'start',
      '--project=checkout',
      '--place',
      'push:migrate@$reviewed',
      '--no-agent',
      '--detach',
      '--json',
    ]);
    expect(trialStart('checkout', push, reviewed, repository: 'api').sublist(4, 6), <String>['-r', 'api']);
    expect(
      () => trialStart('checkout', push, '9a3c1f2'),
      throwsArgumentError,
      reason: 'a short id can be met by another',
    );
    const long = '9a3c1f2e4b5d6a7c8e9f0a1b2c3d4e5f6a7b8c9d0e1f2a3b4c5d6e7f8a9b0c1d';
    expect(trialStart('checkout', push, long), contains('push:migrate@$long'), reason: 'a SHA-256 id is a full one');
  });

  // The harm: an argument of the person's command split or run as shell syntax in the container.
  test('an argument with shell syntax stays one argument when the shell reads the typed line', () async {
    final folder = Directory.systemTemp.createTempSync('trial-quote-');
    addTearDown(() => folder.deleteSync(recursive: true));
    final marker = '${folder.path}/injected';
    // Harmless words only: were the quoting broken, the shell would create one marker file in this test's own folder.
    final typed =
        "make\ntest NAME='a b'; touch $marker \$(touch $marker) `touch $marker` | touch $marker\n\n--flag\r\n";
    expect(
      typed.runes.every((rune) => RegExp(r"[A-Za-z0-9 \n\r'=;$()`|/._-]").hasMatch(String.fromCharCode(rune))),
      isTrue,
      reason: 'only the characters this test means to hand a real shell',
    );
    final command = trialCommandFrom(typed);
    expect(command, <String>[
      'make',
      "test NAME='a b'; touch $marker \$(touch $marker) `touch $marker` | touch $marker",
      '--flag',
    ]);
    final line = trialLine(command);
    expect(line, isNot(endsWith('\n')), reason: 'typed, never run');
    final read = await Process.run('/bin/sh', <String>['-c', 'printf "%s\\n" $line']);
    expect(read.exitCode, 0, reason: read.stderr.toString());
    expect(read.stdout, '${command.join('\n')}\n');
    expect(File(marker).existsSync(), isFalse, reason: 'nothing of an argument ran');
  }, skip: Platform.isWindows ? 'POSIX shell quoting is used only on POSIX desktops' : false);

  // The harm: a control character acting on the shell's line inside the quotes (^U erases it, ^M runs it), so a
  // command runs that the person never sent. Never handed to a shell here: only the check reads them.
  test('an argument holding a control character is refused, kept or typed', () async {
    for (final code in <int>[0x00, 0x01, 0x09, 0x0a, 0x0d, 0x15, 0x1b, 0x1f, 0x7f, 0x80, 0x85, 0x9f]) {
      final argument = 'x${String.fromCharCode(code)}y';
      expect(trialCommandRefused(<String>['make', argument]), isNotNull, reason: 'U+${code.toRadixString(16)}');
    }
    expect(trialCommandRefused(<String>['make', 'tést', 'a b;c', ' ']), isNull);
    final settings = Settings(MemorySettingsStore());
    await settings.load();
    expect(
      () => settings.setTrialCommand('build-01', 'checkout', <String>['x${String.fromCharCode(0x15)}y']),
      throwsArgumentError,
    );
    final stored = Settings(
      MemorySettingsStore(<String, Object?>{
        'trialCommands': <Object?>[
          <String, Object?>{
            'machine': 'build-01',
            'project': 'checkout',
            'command': <Object?>['make', 'x${String.fromCharCode(0x0d)}y'],
          },
        ],
      }),
    );
    await stored.load();
    expect(stored.trialCommand('build-01', 'checkout'), isNull);
  });

  Readiness said(String outcome, {bool ready = false, String provider = '', String detail = ''}) => Readiness(
    ready: ready,
    outcome: StartOutcome(outcome),
    agent: '',
    provider: provider,
    credential: '',
    detail: detail,
  );

  // The harm: a start nobody checked, as no answer is taken for a yes, or a decision on a review that is out of date.
  test('only a yes is a yes, and a push that moved is told from every other refusal', () {
    TrialCheck read(Object came) => readTrialCheck(came, machine: 'build-01');
    DaemonRefusal place(String reason) =>
        DaemonRefusal('PlaceUnreadable', <String, dynamic>{'reason': reason, 'detail': 'nothing waits as migrate'});
    expect(read(said('READY', ready: true)), isA<TrialCanStart>());
    expect(read(place('MovedSinceReview')), isA<TrialCheckMoved>());
    for (final came in <Object>[
      said('SETTINGS_NOT_ALLOWED'),
      said('VAULT_LOCKED'),
      said('AN_OUTCOME_OF_LATER', detail: 'the moon is full'),
      place('NoSuchPush'),
      const DaemonRefusal('MovedSinceReview', <String, dynamic>{}),
      const DaemonRefusal('VaultLocked', <String, dynamic>{}),
      const Disconnected('gone'),
      const Disconnected('late', reason: DisconnectionReason.timedOut),
      const UnreadableAnswer('outcome is no text'),
      const FeatureNotSupported('CanStart'),
    ]) {
      expect(read(came), isA<TrialHeld>().having((held) => held.words, 'words', isNotEmpty), reason: '$came');
    }
    expect((read(said('AN_OUTCOME_OF_LATER', detail: 'the moon is full')) as TrialHeld).words, contains('moon'));
    expect((read(place('NoSuchPush')) as TrialHeld).words, contains('nothing waits as migrate'));
  });

  // The harm: a refusal that does not say what is wrong, beginning with a provider nobody named.
  test('a provider the machine does not name is said by what the machine says of it', () {
    const detail = "project.yml names a model for 'acme', which this machine does not know";
    expect(said('UNKNOWN_PROVIDER', detail: detail).whatToDo, detail);
    expect(said('UNKNOWN_PROVIDER', provider: 'acme', detail: detail).whatToDo, startsWith('acme is not a provider'));
  });

  // The harm: the yes is for another commit than the one the start pins.
  test('the machine is asked about the push the start names, at its full commit alone', () {
    final asked = trialPlace(push, reviewed).toWire().gatePush!;
    expect(trialStart('checkout', push, reviewed), contains('push:${asked.name}@${asked.commit}'));
    expect(asked.repository, isNull, reason: 'the start names none there');
    expect(() => trialPlace(push, '9a3c1f2'), throwsArgumentError);
  });

  String answer(String commit, Object noAgent, {String mode = 'SHELL'}) =>
      '{"task": "checkout-2", "commit": "$commit", "mode": "$mode", "noAgent": $noAgent}';

  // The harm: a container holding other work, or one with an agent, taken for the reviewed trial.
  test('only an answer naming the reviewed commit, a shell and no agent is a start', () {
    expect(
      readTrialStart(code: 0, said: 'Starting\n${answer(reviewed, true)}\n', reviewed: reviewed),
      isA<TrialStarted>().having((started) => started.task, 'task', 'checkout-2'),
    );
    expect(
      readTrialStart(code: 0, said: answer(other, true), reviewed: reviewed),
      isA<TrialRefused>()
          .having((refused) => refused.task, 'task', 'checkout-2')
          .having((refused) => refused.words, 'words', contains('holds b7e21d4, not 9a3c1f2')),
    );
    expect(
      readTrialStart(code: 0, said: answer(reviewed, false), reviewed: reviewed),
      isA<TrialRefused>().having((refused) => refused.task, 'task', 'checkout-2'),
    );
    expect(
      readTrialStart(
        code: 0,
        said: '{"task": "checkout-2", "commit": "$reviewed", "mode": "SHELL"}',
        reviewed: reviewed,
      ),
      isA<TrialRefused>(),
      reason: 'an absent noAgent is not true',
    );
    expect(
      readTrialStart(
        code: 0,
        said: answer(reviewed, true, mode: 'AGENT'),
        reviewed: reviewed,
      ),
      isA<TrialRefused>(),
    );
    expect(readTrialStart(code: 0, said: '', reviewed: reviewed), isA<TrialFailed>());
    expect(readTrialStart(code: 1, said: answer(reviewed, true), reviewed: reviewed), isA<TrialFailed>());
  });

  // The harm: standard error, which the terminal mixes in, passing an object of its own off as the answer.
  test('an answer is the one object, standing last', () {
    expect(
      readTrialStart(code: 0, said: '${answer(other, true)}\n${answer(reviewed, true)}\n', reviewed: reviewed),
      isA<TrialFailed>(),
      reason: 'two objects',
    );
    expect(
      readTrialStart(code: 0, said: '${answer(reviewed, true)}\nstarted\n', reviewed: reviewed),
      isA<TrialFailed>(),
      reason: 'words after it',
    );
  });

  // The harm: a refused option combination read as some other failure, the person left guessing.
  test('exit 64 says the options were refused together', () {
    expect(
      readTrialStart(code: 64, said: 'porelo: --no-agent with --right', reviewed: reviewed),
      isA<TrialFailed>().having((failed) => failed.words, 'words', contains('refused these start options together')),
    );
  });

  // The harm: a trial made of a push that moved, or a move read into another refusal.
  test('a move since the review is its refusal by its whole name, with its own exit code', () {
    const said = 'porelo: PlaceUnreadable: MovedSinceReview (migrate moved to b7e21d4)\nnothing was created\n';
    expect(readTrialStart(code: 69, said: said, reviewed: reviewed), isA<TrialMoved>());
    expect(readTrialStart(code: 64, said: said, reviewed: reviewed), isA<TrialFailed>());
    for (final near in <String>[
      'porelo: PlaceUnreadable: NoSuchPush',
      'porelo: PlaceUnreadable: MovedSinceReviewOfAnother',
      'porelo: NotPlaceUnreadable: MovedSinceReview',
    ]) {
      expect(
        readTrialStart(code: 69, said: near, reviewed: reviewed),
        isA<TrialFailed>(),
        reason: near,
      );
    }
  });

  // The harm: a push that moved after the start pinned it, whose task the machine took away again, read as another
  // failure, so the review is not read again and the person decides on what they read before.
  test('a move after the pin is its refusal as the JSON the start prints on standard error', () {
    const said =
        'Starting checkout-2 ...\n'
        '{"refused":"PlaceUnreadable","reason":"MovedSinceReview","push":"migrate"}\n';
    expect(readTrialStart(code: 69, said: said, reviewed: reviewed), isA<TrialMoved>());
    expect(readTrialStart(code: 1, said: said, reviewed: reviewed), isA<TrialFailed>());
    for (final near in <String>[
      '{"refused":"PlaceUnreadable","reason":"NoSuchPush"}',
      '{"refused":"Other","reason":"MovedSinceReview"}',
      '{"refused":"PlaceUnreadable","reason":"MovedSinceReviewOfAnother"}',
      'the words {"refused":"PlaceUnreadable","reason":"MovedSinceReview"} inside a line',
    ]) {
      expect(
        readTrialStart(code: 69, said: near, reviewed: reviewed),
        isA<TrialFailed>(),
        reason: near,
      );
    }
  });

  // The harm: what is not known, or known to be the worst, shown as a trusted source or a harmless change.
  test('a warning is always said, the strongest for unknown, E0 or C3', () {
    expect(trialSourceLevel(push), 'unknown');
    expect(trialRiskClass(push), 'unknown');
    expect(trialWarning(push).strong, isTrue);
    PendingPush said(String level, String risk) =>
        PendingPush(name: 'x', commit: reviewed, subject: '', waiting: '', at: '', sourceLevel: level, riskClass: risk);
    expect(trialRiskClass(said('I1', 'C9')), 'unknown');
    expect(trialWarning(said('I1', 'C9')).strong, isTrue);
    expect(trialWarning(said('E0', 'C3')).strong, isTrue);
    expect(trialWarning(said('E0', 'C0')).strong, isTrue);
    expect(trialWarning(said('I1', 'C3')).strong, isTrue);
    final mild = trialWarning(said('I1', 'C0'));
    expect(mild.strong, isFalse);
    expect(mild.words, isNotEmpty);
  });

  // The harm: stopping and removing a task that is not the trial: another project's, one with an agent, or one on
  // another push or commit.
  test('the trial task is the no-agent task of its project on its push and commit', () {
    Task task(String name, {String project = 'checkout', bool noAgent = true, String push = 'migrate', String? at}) =>
        Task.from(
          answers.said(contract.Task.fromJson, <String, dynamic>{
            'name': name,
            'task': 'checkout-2',
            'project': project,
            'noAgent': noAgent,
            'place': <String, dynamic>{
              'gatePush': <String, dynamic>{'name': push, 'commit': ?at},
            },
          }),
        );
    final listed = <Task>[
      task('other-project', project: 'billing', at: reviewed),
      task('with-agent', noAgent: false, at: reviewed),
      task('other-push', push: 'fix', at: reviewed),
      task('other-commit', at: other),
      task('no-commit'),
      task('the-trial', at: reviewed),
    ];
    expect(trialTaskIn(listed, project: 'checkout', push: 'migrate', commit: reviewed)?.name, 'the-trial');
    expect(
      trialTaskIn(listed, project: 'checkout', push: 'migrate', commit: reviewed, task: 'checkout-2')?.name,
      'the-trial',
    );
    expect(trialTaskIn(listed, project: 'checkout', push: 'migrate', commit: reviewed, task: 'checkout-3'), isNull);
    expect(trialTaskIn(listed.sublist(0, 5), project: 'checkout', push: 'migrate', commit: reviewed), isNull);
  });

  // The harm: words written for an agent that a no-agent task has none to read, said as a bare error name.
  test('a refusal for having no agent is said in words', () {
    const refusal = DaemonRefusal('NoAgent', <String, dynamic>{'task': 'checkout-2'});
    expect(tellRefusalWords('checkout-2', refusal), contains('started without an agent'));
  });

  // The harm: a stored command read back as a shell line, or with an element of another type.
  test('the trial command is kept per machine and project, argument by argument', () async {
    final store = MemorySettingsStore();
    final settings = Settings(store);
    await settings.load();
    await settings.setTrialCommand('build-01', 'checkout', <String>['make', 'a b; c']);
    final again = Settings(store);
    await again.load();
    expect(again.trialCommand('build-01', 'checkout'), <String>['make', 'a b; c']);
    expect(again.trialCommand('build-02', 'checkout'), isNull);
    await again.setTrialCommand('build-01', 'checkout', const <String>[]);
    expect(again.trialCommand('build-01', 'checkout'), isNull);
    final mixed = Settings(
      MemorySettingsStore(<String, Object?>{
        'trialCommands': <Object?>[
          <String, Object?>{
            'machine': 'build-01',
            'project': 'checkout',
            'command': <Object?>['make', 1],
          },
        ],
      }),
    );
    await mixed.load();
    expect(mixed.trialCommand('build-01', 'checkout'), isNull);
  });
}
