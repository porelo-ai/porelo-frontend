// Linux only: it stands a daemon on a unix socket, which dart:io cannot open on Windows.
@Tags(<String>['linux'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_mock/mock_daemon.dart';

import '../support/said.dart';

/// What a start puts on the wire for a machine that does not offer everything.
void main() {
  late MockDaemon daemon;
  final asked = <Map<String, dynamic>>[];

  Future<PoreloBackend> on(Set<String>? only) async {
    asked.clear();
    daemon = MockDaemon();
    if (only != null) daemon.offered = {'TaskControl', ...only};
    daemon
      ..stream('Start', (parameters) async* {
        asked.add(parameters);
        yield <String, dynamic>{'exitCode': 0, 'action': 'CREATE'};
      })
      ..method('CanStart', (parameters) {
        asked.add(parameters);
        return said(contract.CanStartAnswer.fromJson, <String, dynamic>{'ready': true}).toJson();
      });
    await daemon.start();
    addTearDown(daemon.stop);
    final backend = PoreloBackend(Backend(socketPath: daemon.socketPath, label: 'orchard'));
    await backend.open();
    return backend;
  }

  // Harm: a start nobody chose anything unusual for is refused for what the window added by itself.
  test('what the window adds by itself is left out where its function is not offered', () async {
    final core = await on({});
    await core.startTask(project: 'checkout', from: 'main', noGate: true, credentials: const {}).toList();
    await core.startAgain(project: 'checkout', task: 'work', noGate: true);
    await core.canStart(project: 'checkout', noGate: true, credentials: const {});
    for (final each in asked) {
      expect(each.keys, isNot(anyOf(contains('certify'), contains('from'), contains('credentials'))));
      expect((each['project'], each['noGate']), ('checkout', true));
    }
    expect(asked, hasLength(3));
  });

  // Harm: the window shows a chat, and the machine starts a task that talks in none.
  test('a chat that was named reaches the machine, and without one nothing is said of any', () async {
    final every = await on(null);
    await every.startTask(project: 'checkout', conversation: 'price-display').toList();
    await every.startTask(project: 'checkout').toList();
    expect(asked.first['conversation'], 'price-display');
    expect(asked.last, isNot(contains('conversation')));
  });

  test('where everything is offered it is sent as before, and no start says noGate', () async {
    final every = await on(null);
    await every.startTask(project: 'checkout', repository: 'one', from: 'main').toList();
    await every.startAgain(project: 'checkout', task: 'work', repository: 'one');
    await every.canStart(project: 'checkout', repository: 'one');
    expect([for (final each in asked) each['certify']], [true, true, null]);
    expect(asked.first['from'], 'main');
    expect(asked, everyElement(isNot(contains('noGate'))));
  });

  // Harm: a machine without certificates alone refuses every start in a repository, or loses the branch it has a gate
  // for.
  test('each addition goes by its own function', () async {
    final gated = await on({'Gate'});
    await gated.startTask(project: 'checkout', repository: 'one', from: 'main').toList();
    expect((asked.single['certify'], asked.single['from']), (null, 'main'));
  });

  // Harm: the person's choice is dropped without a word, and the work starts without what it was given.
  test('what a person or an order chose is sent all the same, and an empty list of rights too', () async {
    final core = await on({});
    expect(core.offered?.offers('Gate'), isFalse);
    final client = await PoreloClient.connect(Backend(socketPath: daemon.socketPath, label: 'orchard'));
    Matcher refusedFor(String input) => throwsA(predicate((Object error) => '$error'.contains(input), 'names $input'));
    await expectLater(
      client.start(project: 'checkout', noGate: true, credentials: const {'token': 'forge'}).toList(),
      refusedFor('credentials'),
    );
    await expectLater(
      client.start(project: 'checkout', noGate: true, readLanded: const ['other']).toList(),
      refusedFor('readLanded'),
    );
    await expectLater(client.start(project: 'checkout', readOnly: true).toList(), refusedFor('readOnly'));
    await client
        .start(project: 'checkout', noGate: true, rights: const [], given: const {}, projectServices: false)
        .toList();
    expect(asked.single['rights'], isEmpty);
    expect(asked.single.keys, isNot(anyOf(contains('given'), contains('projectServices'))));
  });

  // Harm: a start that only reads is refused for the noGate beside it, on a machine that would take it.
  test('a start that only reads carries no noGate on a machine without a gate, asked or started', () async {
    final reads = await on({'Projects'});
    final client = await PoreloClient.connect(Backend(socketPath: daemon.socketPath, label: 'orchard'));
    for (final (readOnly, every) in [(true, false), (false, true)]) {
      asked.clear();
      final parts = StartParts(rights: const [], projectServices: false, readOnly: readOnly, allRepositories: every);
      final (agent, model, mode, prompt) = ('an-agent', 'big-model', Mode.unattended, 'Read it');
      await reads.startOrdered(
        project: 'checkout',
        repository: 'one',
        agent: agent,
        model: model,
        mode: mode,
        prompt: prompt,
        parts: parts,
      );
      await reads.startTask(project: 'checkout', task: 'work', readOnly: readOnly, allRepositories: every).toList();
      await reads.startAgain(project: 'checkout', task: 'work', readOnly: readOnly, allRepositories: every);
      expect(asked, hasLength(3));
      for (final each in asked) {
        expect(each.keys, isNot(contains('noGate')));
        expect((each['readOnly'], each['allRepositories']), (readOnly ? true : null, every ? true : null));
      }
    }
    asked.clear();
    await client.canStart(project: 'checkout', allRepositories: true);
    expect(asked.single['allRepositories'], isTrue);
    expect(asked.single.keys, isNot(contains('noGate')));
  });

  // Harm: a task runs without the folder the window shows it has, or with it and without the reminder.
  test('a folder of the machine and its acceptance both reach it, as it named the folder', () async {
    final gives = await on({'Gate', 'HostDirectory'});
    await gives
        .startTask(project: 'checkout', repository: 'one', hostFolder: '/srv/exchange ', insecureAccepted: true)
        .toList();
    expect((asked.single['hostDirectory'], asked.single['hostDirectoryAccepted']), ('/srv/exchange ', true));

    await expectLater(
      gives.startTask(project: 'checkout', repository: 'one', hostFolder: '/srv/exchange').toList(),
      throwsA(anything),
    );
    expect(asked, hasLength(1), reason: 'without the acceptance nothing leaves the window');
  });

  // Harm: a start that offers no such choice gives a folder nobody chose for it, or is refused for one.
  test('every other start names neither, also after one with a folder', () async {
    final gives = await on({'Gate', 'Projects', 'HostDirectory'});
    await gives
        .startTask(project: 'checkout', repository: 'one', hostFolder: '/srv/exchange', insecureAccepted: true)
        .toList();
    asked.clear();
    daemon.stream('StartReview', (parameters) async* {
      asked.add(parameters);
      yield <String, dynamic>{
        'task': 'review-1',
        'start': <String, dynamic>{'exitCode': 0},
      };
    });

    // A start of the form without a folder, one of several agents, a dry run, a stopped task's, a planner's order and
    // a review.
    await gives.startTask(project: 'checkout', repository: 'one').toList();
    await gives.startTask(project: 'checkout', repository: 'one', agent: 'an-agent', now: true).toList();
    await gives.startTask(project: 'checkout', repository: 'one', dryRun: true).toList();
    await gives.startAgain(project: 'checkout', task: 'work', repository: 'one');
    await gives.startOrdered(
      project: 'checkout',
      repository: 'one',
      agent: 'an-agent',
      model: 'big-model',
      mode: Mode.agent,
      prompt: 'Work on it',
      parts: const StartParts(rights: [], projectServices: false),
    );
    await gives.startReview(checkout: '/home/me/shop', url: 'https://git.example.org/a/shop/pulls/1').toList();
    expect(asked, hasLength(6));
    for (final each in asked) {
      expect(each.keys, isNot(anyOf(contains('hostDirectory'), contains('hostDirectoryAccepted'))));
    }
  });

  // Harm: a machine that knows no such folder starts the task, and it runs without what it was given.
  test('a machine that does not say it gives folders is sent no start with one', () async {
    final older = await on({'Gate'});
    await expectLater(
      older
          .startTask(project: 'checkout', repository: 'one', hostFolder: '/srv/exchange', insecureAccepted: true)
          .toList(),
      throwsA(isA<FeatureNotSupported>()),
    );
    expect(daemon.asked.keys, isNot(contains('TaskControl/Start')));
  });

  // Harm: a task's folder is taken for none, or for one beside it, and is lost when the task is made again.
  test('a task keeps its folder as the machine says it, apart from none and from not said', () async {
    final gives = await on(null);
    for (final (named, kept) in [
      ({'path': '/srv/exchange ', 'place': '/porelo/exchange'}, '/srv/exchange '),
      ({'path': ''}, ''),
      (null, null),
    ]) {
      daemon.method(
        'List',
        (_) => said(contract.ListAnswer.fromJson, <String, dynamic>{
          'tasks': [
            <String, dynamic>{'name': 'work', 'hostDirectory': ?named},
          ],
        }).toJson(),
      );
      expect((await gives.tasks()).single.hostFolder, kept);
    }
  });

  // Harm: the machine's yes is for another start than the one that is made.
  test('a trial is asked about with what its start names, and nothing else', () async {
    const commit = '9a3c1f2e4b5d6a7c8e9f0a1b2c3d4e5f6a7b8c9d';
    final every = await on(null);
    const place = RunPlace(gatePush: (repository: null, name: 'migrate'), gatePushCommit: commit);
    await every.canStartTrial(project: 'checkout', repository: 'one', place: place);
    await every.canStartTrial(project: 'checkout', place: place);
    final whole = <String, dynamic>{
      'project': 'checkout',
      'noAgent': true,
      'place': <String, dynamic>{
        'gatePush': <String, dynamic>{'name': 'migrate', 'commit': commit},
      },
    };
    expect(asked, [
      {...whole, 'repository': 'one'},
      whole,
    ]);
  });

  // Harm: the machine is asked for what it said it does not have.
  test('a call of a function that is not offered is answered here, and never reaches the machine', () async {
    final core = await on({});
    await expectLater(core.credentials(), throwsA(isA<FeatureNotSupported>()));
    await expectLater(core.talk(), emitsError(isA<FeatureNotSupported>()));
    expect(daemon.asked.keys, everyElement(startsWith('TaskControl/')));
  });
}
