import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/agent_sign_in.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/folder_choice.dart' show folderShown;
import 'package:porelo_frontend/src/app/operations.dart';
import 'package:porelo_frontend/src/app/start_refusals.dart';

String _words(String name, [Map<String, dynamic> parameters = const <String, dynamic>{}]) =>
    startRefusalWords(DaemonRefusal(name, parameters), machine: 'build-host');

void main() {
  // Harm: a start refused through a planner shows only Porelo's name for it, and the person cannot act on it.
  test('a refusal known by its name alone is said as the window says its own', () {
    expect(
      namedStartRefusalWords(
        'SignInNeeded',
        machine: 'box',
        parameters: {'agent': 'claude'},
        agentLabel: 'Claude Code',
      ),
      'Claude Code is not signed in on box, so nothing was started. Sign it in there, then start again.',
    );
    expect(
      namedStartRefusalWords('SignInNeeded', machine: 'box', parameters: {'agent': 'claude'}),
      startsWith('claude is not signed in on box'),
    );
    expect(namedStartRefusalWords('Odd', machine: 'box', detail: 'The disk is full'), 'box refused: The disk is full.');
    for (final bare in [
      namedStartRefusalWords('Odd', machine: 'box'),
      namedStartRefusalWords('Odd', machine: 'box', parameters: {'token': 'abc'}, detail: ' '),
    ]) {
      expect(bare, contains('Try again'));
      expect(bare, isNot(contains('abc')));
    }
    expect(namedStartRefusalWords('Odd', machine: 'box', parameters: {'reason': 'NEW_CODE'}), contains('Try again'));
    // A value that is no text may hold anything, a secret among it.
    expect(
      namedStartRefusalWords(
        'SignInNeeded',
        machine: 'box',
        parameters: {
          'agent': {'token': 'abc'},
        },
      ),
      isNot(contains('abc')),
    );
  });

  // Harm: a machine's words on a repository show the token its address carries.
  test('a refusal given by name shows no secret of an address, and no control character', () {
    final words = namedStartRefusalWords(
      'Odd',
      machine: 'box',
      detail: 'cannot read https://me:s3cret@example.org/a.git?token=abc\nat all',
    );
    expect(words, contains('example.org/a.git'));
    for (final hidden in ['s3cret', 'abc', '\n']) {
      expect(words, isNot(contains(hidden)));
    }
  });

  // Harm: a person does not learn why the folder was not given, or looks for one by a name that is not its own.
  test("each reason a machine's folder is not given is said in words, with the folder as it is", () {
    String refused(Map<String, dynamic> parameters) => _words('HostDirectoryRefused', parameters);
    final said = {
      'NOT_ACCEPTED': 'was not accepted',
      'NOT_THERE': 'not there any more',
      'NO_FOLDER': 'is no folder',
      'KEPT_CLOSED': 'keeps it closed to every task',
      'NO_ACCESS_LISTS': 'keeps no access lists',
      'REPLACED': 'another one stands in its place now',
    };
    for (final MapEntry(key: reason, value: words) in said.entries) {
      final whole = refused({'path': '/srv/exchange', 'reason': reason});
      expect(whole, startsWith('Nothing was started on build-host: the folder /srv/exchange cannot be given'));
      expect(whole, contains(words));
      expect(whole, isNot(contains(reason)));
      expect(whole, isNot(contains('hoose')), reason: 'a stopped task started again has no folder to choose');
    }
    expect(refused({'path': '/srv/exchange', 'reason': 'ON_FIRE'}), contains('ON_FIRE'));
    expect(refused({'path': '/srv/exchange'}), contains('gave no reason'));

    final hidden = '/srv/ex${String.fromCharCode(0x202E)}change ';
    final shown = refused({'path': hidden, 'reason': 'NOT_THERE'});
    expect(shown, contains(folderShown(hidden)));
    expect(shown, isNot(contains(String.fromCharCode(0x202E))));
    expect(folderShown(hidden), isNot(folderShown(hidden.trimRight())), reason: 'the space at its end is seen');
  });

  // Harm: a person reads a type name and does not know that a sign-in is missing, or where; every other refusal of
  // Start reads as a riddle the same way.
  group("each of Start's refusals is said in words, never by the wire's type name", () {
    test('a missing sign-in names the agent and the machine, and that a sign-in runs where one does', () {
      final missing = _words('SignInNeeded', {'agent': 'claude'});
      expect(missing, contains('claude is not signed in on build-host'));
      expect(missing, contains('Sign it in there, then start again'));
      expect(missing, isNot(contains('already runs')));

      final running = _words('SignInNeeded', {'agent': 'claude', 'running': 'porelo-login-claude'});
      expect(running, contains('claude is not signed in on build-host'));
      expect(running, contains('A sign-in to it already runs there'));
      expect(_words('SignInNeeded', {'agent': 'claude', 'running': ''}), contains('already runs'));
    });

    test('the agent is called by its label where the machine gave one', () {
      final words = startRefusalWords(const SignInNeeded('claude', label: 'Claude Code'), machine: 'build-host');
      expect(words, startsWith('Claude Code is not signed in on build-host'));
    });

    test("a missing sign-in passed through Start's stream is the typed refusal, said alike", () async {
      final refused = Stream<StartProgress>.error(
        const DaemonRefusal('SignInNeeded', <String, dynamic>{'agent': 'claude'}),
      ).transform(startRefusalsSaid);
      await expectLater(refused, emitsError(isA<SignInNeeded>().having((it) => it.agent, 'agent', 'claude')));
    });

    test('every other refusal of Start in its own words, naming what it is about', () {
      final said = <String, String>{
        'VaultLocked': _words('VaultLocked'),
        'FirstStartRefused': _words('FirstStartRefused', {
          'reason': 'MOVED_ON',
          'detail': 'The project file changed since it was read',
        }),
        'UnknownHostKey': _words('UnknownHostKey', {
          'host': 'git.example.org',
          'hostKeys': <Object>[],
          'detail': 'Trust its key first',
        }),
        'BranchTaken': _words('BranchTaken', {
          'task': 'fix',
          'branch': 'porelo/fix',
          'detail': 'Another task holds it',
        }),
        'ContainerNameTaken': _words('ContainerNameTaken', {
          'container': 'porelo-demo-fix',
          'project': 'demo',
          'task': 'fix',
          'ownerProject': 'other',
          'ownerTask': 'mend',
        }),
        'AlreadyStarting': _words('AlreadyStarting', {'task': 'fix'}),
        'MadeWithAnother': _words('MadeWithAnother', {'task': 'fix', 'agent': 'codex', 'model': ''}),
        'NoSuchTask': _words('NoSuchTask', {'task': 'fix'}),
        'ReviewKeepsClass': _words('ReviewKeepsClass', {'task': 'review-7', 'securityClass': 'online', 'detail': 'x'}),
        'EarlierWorkWaits': _words('EarlierWorkWaits', {'task': 'fix', 'commit': '', 'subject': ''}),
        'UpstreamUnreadable': _words('UpstreamUnreadable', {'cause': 'NOT_FOUND', 'detail': '', 'fix': ''}),
        'NoSuchDestination': _words('NoSuchDestination', {'name': 'extra'}),
      };
      for (final MapEntry(key: name, value: words) in said.entries) {
        expect(words, isNot(contains(name)), reason: '$name is said in words, not by its name');
        expect(words, isNotEmpty, reason: name);
      }
      expect(said['VaultLocked'], contains('The vault on build-host is locked'));
      expect(said['FirstStartRefused'], contains('The project file changed since it was read'));
      expect(said['UnknownHostKey'], allOf(contains('git.example.org'), contains('Trust its key first')));
      expect(said['BranchTaken'], allOf(contains('porelo/fix'), contains('Another task holds it')));
      expect(said['ContainerNameTaken'], allOf(contains('porelo-demo-fix'), contains('mend of other')));
      expect(said['AlreadyStarting'], contains('fix is being started on build-host'));
      expect(said['MadeWithAnother'], contains('codex'));
      expect(said['NoSuchTask'], contains('build-host has no task fix'));
      expect(said['ReviewKeepsClass'], allOf(contains('review-7 reviews it and is online'), contains('Choose Online')));
      expect(
        _words('ReviewKeepsClass', {'task': 'review-7', 'securityClass': '', 'detail': 'x'}),
        allOf(contains('cannot be read'), contains('Remove that task')),
      );
      expect(
        _words('ReviewKeepsClass', {'task': 'review\n${'7' * 400}', 'securityClass': 'online'}),
        allOf(isNot(contains('\n')), isNot(contains('7' * 301))),
        reason: 'the name is a machine\'s text',
      );
      expect(said['EarlierWorkWaits'], contains('still waits at the gate'));
      expect(said['NoSuchDestination'], contains('The credential extra'));
    });

    // Harm: a start this computer refused to certify, or one of another class, is told to add a key on the machine.
    test('a missing key is told by its kind, for an online review alone', () {
      const refused = OperationFailed(65, reason: 'certification_refused');
      expect(reviewClassRefusalWords(refused, online: true), contains('add an Ed25519 key'));
      expect(reviewClassRefusalWords(refused, online: false), isNull);
      expect(
        reviewClassRefusalWords(
          const OperationFailed(65, reason: 'certification_refused', notCertified: true),
          online: true,
        ),
        isNull,
      );
      expect(
        reviewClassRefusalWords(const OperationFailed(65, reason: 'x', said: 'certification_refused'), online: true),
        isNull,
      );
    });

    // Harm: a state path blocks a start, but the person is told neither where it is nor where to learn more.
    test('a path holding a container name names the path, machine and doctor', () {
      const blocking = '/home/a/.local/state/porelo/transport/old-record';
      final words = _words('ContainerNameTaken', {
        'container': 'porelo-demo-fix',
        'project': 'demo',
        'task': 'fix',
        'blocking': blocking,
      });

      expect(words, startsWith('fix was not started: its container porelo-demo-fix is held by '));
      expect(words, contains('$blocking on build-host'));
      expect(words, contains("$blocking on build-host. 'porelo doctor' there says more."));
      expect(words, isNot(contains('does not recognize')), reason: 'the path may be a leftover or unreadable as well');
      expect(words, isNot(contains('something build-host cannot name')));
    });

    // Harm: a machine's long path fills the refusal, or its controls break or turn around the line.
    test('a blocking path is shortened, preserves Unicode and writes out controls', () {
      final blocking = '/${'a' * 299}';
      String words(String path) =>
          _words('ContainerNameTaken', {'container': 'porelo-demo-fix', 'task': 'fix', 'blocking': path});

      final shortened = words(blocking);
      expect(shortened, contains('/${'a' * 63} … cut on build-host'));
      expect(shortened, isNot(contains(blocking)));
      expect(shortened, contains("'porelo doctor' there says more."));
      expect(words('/home/jörg/alt'), contains('/home/jörg/alt on build-host'));
      expect(words('/old\n${String.fromCharCode(0x202e)}-record'), contains(r'/old\n\u{202e}-record on build-host'));
    });

    test('an absent or empty blocking path keeps the known owner or unnamed holder', () {
      for (final extra in <Map<String, dynamic>>[
        {},
        {'blocking': null},
        {'blocking': ''},
      ]) {
        final parameters = <String, dynamic>{'container': 'porelo-demo-fix', 'task': 'fix', ...extra};
        final unnamed = _words('ContainerNameTaken', parameters);
        expect(unnamed, contains('something build-host cannot name'));
        expect(unnamed, endsWith('Choose another task name.'));
        final owned = _words('ContainerNameTaken', {...parameters, 'ownerTask': 'mend', 'ownerProject': 'other'});
        expect(owned, contains('the task mend of other'));
        expect(owned, endsWith('Choose another task name.'));
      }
    });

    // Harm: a person reads a wire name and cannot tell which right a task holds, or reads one label for another right.
    test('each of Porelo\'s rights has its own plain words, and one the window does not know its name', () {
      const labels = <String, String>{
        'push': 'push work to the gate',
        'reply': 'reply in threads',
        'openThreads': 'open threads',
        'resolveThreads': 'resolve threads',
        'start': 'start tasks',
        'stop': 'stop the tasks it started',
        'done': 'report its own end',
        'report': 'hand back a result',
        'reject': 'reject a waiting push',
      };
      for (final MapEntry(key: right, value: label) in labels.entries) {
        expect(rightLabel(right), label, reason: right);
      }
      expect(rightLabel('mergeThreads'), 'mergeThreads', reason: 'said by its raw name, never left out');
    });

    // Harm: a name the machine sent breaks the line it is said in, turns its text around or fills the window.
    test('a right or a rule the machine sent is said without controls and never longer than a name', () {
      expect(rightLabel('merge${String.fromCharCode(0x202e)}Threads\nnow'), 'mergeThreadsnow');
      expect(
        _words('StartRuleBroken', {'rule': 'r' * 200, 'detail': ''}),
        'build-host refused the start: it breaks the rule ${'r' * 64}….',
      );
    });

    // Harm: a refusal no method of the machine answers keeps words of its own, and a later machine's error of that
    // name is said with values the window never checked.
    test('a missing right, which no call answers, is worded like any refusal the window does not know', () {
      final bare = _words('RightMissing', {'right': 'push', 'act': 'hunter2-secret'});
      expect(bare, 'build-host refused (RightMissing: right, act).');
      expect(bare, isNot(contains('hunter2-secret')), reason: 'no value is ever shown');
    });

    test('changed rights on a resume say that a new task is needed', () {
      final changed = _words('RightsChanged');
      expect(changed, contains('keeps the workspace, equipment and rights it was started with'));
      expect(changed, contains('Start a new task'));
      expect(changed, isNot(contains('RightsChanged')));
    });

    test("a broken rule of a start is said in words, the machine's detail beside it", () {
      const known = <String, String>{
        'foreignWorkLeadsOut': 'cannot hold project services',
        'foreignWorkNamesNoRights': 'must be started with its rights named',
        'rejectWithPush': 'together with the right to push',
        'rejectOverOwnWork': 'cannot reject its own work',
        'pushWithoutOwnWork': 'only a task on its own work',
        'exceedsParent': 'more than the task that started it',
      };
      for (final MapEntry(key: rule, value: part) in known.entries) {
        final words = _words('StartRuleBroken', {'rule': rule, 'detail': 'read\nOnly'});
        expect(words, startsWith('build-host refused the start: '), reason: rule);
        expect(words, contains(part), reason: rule);
        // The machine's detail names the part that breaks the rule, a word and no sentence: said as that, on one line.
        expect(words, endsWith('. What breaks it: readOnly.'), reason: rule);
        expect(words, isNot(contains(rule)), reason: '$rule is said in words');
        expect(words, isNot(contains('StartRuleBroken')), reason: rule);
      }
      expect(
        _words('StartRuleBroken', {'rule': 'somethingNew', 'detail': ''}),
        'build-host refused the start: it breaks the rule somethingNew.',
      );
    });

    test('a refused parameter keeps the generic words, since it is no refusal of a start', () {
      expect(
        startRefusalWords(
          const DaemonRefusal('InvalidParameter', <String, dynamic>{'parameter': 'task'}),
          machine: 'build-host',
        ),
        'build-host refused (InvalidParameter: parameter).',
      );
    });

    test('an unknown refusal is said by its detail, and without one never by its type name alone', () {
      expect(
        _words('SomethingNew', {'detail': 'The moon is in the way'}),
        'build-host refused: The moon is in the way.',
      );
      // Harm: a value the machine sent with an unknown refusal, a secret among them, is shown on screen.
      final bare = _words('SomethingNew', {'which': 'moon', 'token': 'hunter2-secret'});
      expect(bare, 'build-host refused (SomethingNew: which, token).');
      expect(bare, isNot(contains('moon')), reason: 'no value is ever shown');
      expect(bare, isNot(contains('hunter2-secret')), reason: 'no value is ever shown');
    });
  });

  // Harm: a start refused for a sign-in ends its operation with the wire's error as its last line, and the person
  // does not know which agent needs signing in, or where.
  test("a start's operation refused for a missing sign-in ends in words naming the agent and the machine", () async {
    final operations = Operations(saveDelay: Duration.zero);
    final output = StreamController<Object>();
    final operation = operations.run(title: 'Start work in demo', machine: 'build-host', output: output.stream);
    output.addError(startRefusalSaid(const DaemonRefusal('SignInNeeded', <String, dynamic>{'agent': 'claude'})));
    await output.close();
    await pumpEventQueue();

    expect(operation.failed, isTrue);
    expect(operation.summary, startsWith('claude is not signed in on build-host'));
    expect(operation.summary, isNot(contains('SignInNeeded')));
    operations.dispose();
  });

  // Harm: a failure of an operation that is no start, a stop or a removal, reads as a refused start, and the person
  // looks for a start that never was.
  test('a stop or a removal that fails is said in words that fit it, never as a start', () async {
    final operations = Operations(saveDelay: Duration.zero);
    final failures = <String, Object>{
      'Stop fix': const DaemonRefusal('NoSuchTask', <String, dynamic>{'task': 'fix'}),
      'Remove fix': const DaemonRefusal('VaultLocked'),
      'Remove mend': const DaemonRefusal('HoldsWork', <String, dynamic>{'files': 3}),
    };
    final ended = <Operation>[];
    for (final MapEntry(key: title, value: failure) in failures.entries) {
      final output = StreamController<Object>();
      ended.add(operations.run(title: title, machine: 'build-host', output: output.stream));
      output.addError(failure);
      await output.close();
    }
    await pumpEventQueue();

    for (final operation in ended) {
      expect(operation.failed, isTrue);
      expect(operation.summary, contains('build-host'), reason: operation.title);
      expect(operation.summary.toLowerCase(), isNot(contains('start')), reason: operation.title);
    }
    operations.dispose();
  });

  group('the sign-ins starts were refused for', () {
    // Harm: every refused start of one agent adds a row of its own, and Needs you fills with the same sign-in.
    test('a second refusal for the same machine and agent adds no second row', () {
      final needed = SignInsNeeded();
      var made = 0;
      SigningIn make() {
        made++;
        return SigningIn();
      }

      expect(needed.need('build-host', 'claude', make), isTrue);
      expect(needed.need('build-host', 'claude', make), isTrue, reason: 'its row still stands');
      expect(needed.need('laptop', 'claude', make), isTrue);
      expect(made, 2, reason: 'one sign-in per machine and agent');
      expect(needed.all, hasLength(2));
      needed.dispose();
    });

    // Harm: a sign-in for a machine no longer watched stays offered, and its press asks a machine nobody watches.
    test('a row is dropped once its machine is no longer watched', () {
      final needed = SignInsNeeded();
      needed
        ..need('build-host', 'claude', () => SigningIn()..machine = 'build-host')
        ..need('laptop', 'claude', () => SigningIn()..machine = 'laptop');

      needed.keepOnly((machine) => machine == 'laptop');

      expect(needed.all.map((each) => each.machine), ['laptop']);
      needed.dispose();
    });
  });

  // Harm: a review is refused and the person reads a type's name, or words that hide what the forge said.
  test('each refusal of a review is said in words', () {
    for (final (name, parameters, words) in [
      ('UnknownForge', {'host': 'git.example.org'}, 'Porelo does not know which forge git.example.org is.'),
      ('NoSuchPullRequest', {'url': 'https://git.example.org/pulls/1'}, 'the forge has no such pull request any more.'),
      ('PlaceUnreadable', {'reason': 'MissingForgeToken'}, 'no credential for its forge is stored on the machine.'),
      ('PlaceUnreadable', {'reason': 'Unreachable'}, 'the forge did not answer.'),
      ('PlaceUnreadable', {'reason': 'NotInProject'}, 'the pull request is not one of this checkout’s repository.'),
      ('ForgeRateLimited', {'host': 'git.example.org', 'retryAfter': 90}, 'ask again in 2 min.'),
      ('ForgeRateLimited', {'retryAfter': 90, 'detail': 'the forge said slow down'}, 'the forge said slow down.'),
      ('ReviewWorking', {'task': 'review-1', 'detail': 'review-1 works on it now'}, 'review-1 works on it now.'),
      ('PullRequestEnded', {'detail': 'it was merged'}, 'it was merged.'),
    ]) {
      expect(startRefusalWords(DaemonRefusal(name, parameters), machine: 'build-host'), endsWith(words));
    }
  });
}
