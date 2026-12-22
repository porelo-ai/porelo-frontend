// Linux only: it stands the mock daemon on a unix socket.
@Tags(<String>['linux'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/gate.dart' as contract;
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_contracts_wire/wire.dart' show BrokenAnswer;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_mock/mock_daemon.dart';

import '../support/said.dart';

/// A task on several repositories is read whole or not at all: a source or a state lost on the way would show work as
/// released where it is not.
const _push = <String, dynamic>{
  'directory': 'libs/core',
  'address': 'https://forge.example.org/acme/core.git',
  'branch': 'porelo/fix',
  'state': 'pushed',
  'commit': '0123456789abcdef0123456789abcdef01234567',
  'at': '2026-01-02T03:04:05Z',
  'detail': 'as a new branch',
};

const _source = <String, dynamic>{
  'directory': 'libs/core',
  'address': 'https://forge.example.org/acme/core.git',
  'branch': 'porelo/fix',
  'pushChecked': false,
  'push': _push,
  'builds': <dynamic>[
    <String, dynamic>{'commit': '0123456789abcdef', 'verdict': 'running'},
  ],
  'buildReader': 'forgejo',
  'buildProblem': 'not reachable',
  'buildsCredential': <String, dynamic>{
    'for': 'builds',
    'storeCommand': <String>['porelo', 'x'],
    'afterStore': 'restart',
  },
};

Task _task(Map<String, dynamic> more) =>
    Task.from(said(contract.Task.fromJson, <String, dynamic>{'name': 'porelo-checkout-fix', ...more}));

void main() {
  test('every field of a source and of its last release is read', () {
    final task = _task(const <String, dynamic>{
      'sources': <dynamic>[_source],
      'built': 'pending',
      'checkoutMade': <String, dynamic>{'path': '/srv/all', 'project': 'default', 'repository': 'all'},
    });
    final source = task.sources!.single;
    expect(
      (source.directory, source.address, source.branch),
      ('libs/core', 'https://forge.example.org/acme/core.git', 'porelo/fix'),
    );
    expect(source.pushChecked, isFalse);
    expect(source.builds!.single.verdict, 'running');
    expect((source.buildReader, source.buildProblem), ('forgejo', 'not reachable'));
    expect(source.buildsCredential!.storeCommand, <String>['porelo', 'x']);
    final push = source.push!;
    expect(
      (push.directory, push.address, push.branch),
      ('libs/core', 'https://forge.example.org/acme/core.git', 'porelo/fix'),
    );
    expect(
      (push.state, push.commit, push.at, push.detail),
      ('pushed', '0123456789abcdef0123456789abcdef01234567', '2026-01-02T03:04:05Z', 'as a new branch'),
    );
    expect(push.pushed, isTrue);
    expect(task.built, 'pending');
    expect(
      (task.checkoutMade!.path, task.checkoutMade!.project, task.checkoutMade!.repository),
      ('/srv/all', 'default', 'all'),
    );
    expect(task.onSeveralRepositories, isTrue);
  });

  test('what a machine leaves out stays unknown, and a row without its sources is none', () {
    final task = _task(const <String, dynamic>{});
    expect(task.sources, isEmpty);
    expect((task.built, task.checkoutMade), (null, null));
    final whole = said(contract.TaskSource.fromJson, const <String, dynamic>{'directory': 'a'});
    expect((TaskSource.from(whole).push, TaskSource.from(whole).buildsCredential), (null, null));
    for (final missing in <String>['pushChecked', 'builds', 'buildReader', 'buildProblem']) {
      expect(
        () => contract.TaskSource.fromJson(whole.toJson()..remove(missing)),
        throwsA(isA<BrokenAnswer>()),
        reason: missing,
      );
    }
    expect(
      () => contract.Task.fromJson(said(contract.Task.fromJson).toJson()..remove('sources')),
      throwsA(isA<BrokenAnswer>()),
    );
  });

  test('a list with an entry that cannot be read refuses the answer, never a shorter one', () {
    for (final read in <Object? Function()>[
      () => _task(const <String, dynamic>{
        'sources': <dynamic>[_source, 'apps/web'],
      }),
      () => said(contract.TaskSource.fromJson, <String, dynamic>{
        ..._source,
        'builds': <dynamic>['x'],
      }),
      () => said(contract.ApproveAnswer.fromJson, const <String, dynamic>{
        'sources': <dynamic>[_push, 7],
      }),
    ]) {
      expect(read, throwsA(isA<BrokenAnswer>()));
    }
  });

  test('a state or a built word of a later Porelo is kept as it came, and is not a push', () {
    expect(_task(const <String, dynamic>{'built': 'partly'}).built, 'partly');
    final later = SourcePush.from(said(contract.SourcePush.fromJson, <String, dynamic>{..._push, 'state': 'queued'}));
    expect((later.state, later.settled), ('queued', false));
  });

  test('a push without its commit, or a release in another shape, is not taken as pushed', () {
    expect(
      SourcePush.from(said(contract.SourcePush.fromJson, <String, dynamic>{..._push, 'commit': ''})).settled,
      isFalse,
    );
    expect(
      () => said(contract.TaskSource.fromJson, <String, dynamic>{..._source, 'push': 'pushed'}),
      throwsA(isA<BrokenAnswer>()),
    );
  });

  group('over the wire', () {
    late MockDaemon daemon;

    setUp(() async {
      daemon = MockDaemon();
      await daemon.start();
    });

    tearDown(() => daemon.stop());

    Future<PoreloClient> connect() => PoreloClient.connect(Backend(socketPath: daemon.socketPath, label: 'mock'));

    test('an approval without a branch sends none, and reads what each repository got', () async {
      Map<String, dynamic>? asked;
      daemon.method('Approve', (parameters) {
        asked = parameters;
        return <String, dynamic>{
          'forwarded': '',
          'branch': '',
          'sources': <dynamic>[_push],
          'outsideSources': <dynamic>['README.md'],
        };
      });
      final answer = await (await connect()).approve('default', 'fix', null, commit: 'c0');
      expect(asked!.containsKey('branch'), isFalse);
      expect(answer.sources!.single.pushed, isTrue);
      expect(answer.outsideSources, <String>['README.md']);
    });

    test('a refusal for some repositories is read field by field', () async {
      daemon.method(
        'Approve',
        (_) => throw const MockRefusal('SourcePushRefused', <String, dynamic>{
          'name': 'fix',
          'sources': <dynamic>[
            _push,
            <String, dynamic>{
              'directory': 'apps/web',
              'address': 'https://forge.example.org/acme/web.git',
              'branch': 'porelo/fix',
              'state': 'refused',
              'commit': '',
              'at': '',
              'detail': 'no write access',
            },
          ],
        }),
      );
      await expectLater(
        (await connect()).approve('default', 'fix', 'main'),
        throwsA(
          isA<SourcePushRefused>()
              .having((refusal) => refusal.push, 'push', 'fix')
              .having((refusal) => refusal.sources!.map((each) => each.state), 'states', ['pushed', 'refused'])
              .having((refusal) => refusal.sources!.last.detail, 'detail', 'no write access'),
        ),
      );
    });

    test('a review names the files no repository gets', () async {
      daemon.method(
        'Review',
        (_) => said(contract.ReviewAnswer.fromJson, <String, dynamic>{
          'diff': '',
          'log': '',
          'outsideSources': <dynamic>['README.md'],
        }).toJson(),
      );
      expect((await (await connect()).review('default', 'fix')).outsideSources, <String>['README.md']);
    });
  });
}
