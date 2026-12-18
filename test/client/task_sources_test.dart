// Linux only: it stands the mock daemon on a unix socket.
@Tags(<String>['linux'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_mock/mock_daemon.dart';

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

Task _task(Map<String, dynamic> more) => Task.from(<String, dynamic>{'name': 'porelo-checkout-fix', ...more});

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

  test('what an older machine leaves out stays unknown', () {
    final task = _task(const <String, dynamic>{});
    expect((task.sources, task.sourcesUnread, task.built, task.checkoutMade), (null, false, null, null));
    final source = TaskSource.from(const <String, dynamic>{'directory': 'a'});
    expect([
      source.pushChecked,
      source.push,
      source.builds,
      source.buildReader,
      source.buildProblem,
    ], everyElement(isNull));
  });

  test('a list with an entry that cannot be read is unread, never a shorter one', () {
    final task = _task(const <String, dynamic>{
      'sources': <dynamic>[_source, 'apps/web'],
    });
    expect((task.sources, task.sourcesUnread, task.onSeveralRepositories), (null, true, true));
    expect(
      TaskSource.from(<String, dynamic>{
        ..._source,
        'builds': <dynamic>['x'],
      }).builds,
      isNull,
    );
    expect(
      ForwardedPush.from(const <String, dynamic>{
        'sources': <dynamic>[_push, 7],
      }).sourcesUnread,
      isTrue,
    );
  });

  test('a state or a built word of a later Porelo is kept as it came, and is not a push', () {
    expect(_task(const <String, dynamic>{'built': 'partly'}).built, 'partly');
    final later = SourcePush.from(<String, dynamic>{..._push, 'state': 'queued'});
    expect((later.state, later.settled), ('queued', false));
  });

  test('a push without its commit, or a release in another shape, is not taken as pushed', () {
    expect(SourcePush.from(<String, dynamic>{..._push, 'commit': ''}).settled, isFalse);
    final odd = TaskSource.from(<String, dynamic>{..._source, 'push': 'pushed'}).push;
    expect(odd?.settled, isFalse);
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
          'outsideSources': <dynamic>['README.md', 7],
        };
      });
      final answer = await (await connect()).approve('default', 'fix', null, commit: 'c0');
      expect(asked!.containsKey('branch'), isFalse);
      expect(answer.sources!.single.pushed, isTrue);
      expect(answer.outsideSources, <String>['README.md', '']);
    });

    test('a refusal for some repositories is read field by field', () async {
      daemon.method(
        'Approve',
        (_) => throw const MockRefusal('org.fuin.porelo.Tasks1.SourcePushRefused', <String, dynamic>{
          'name': 'fix',
          'sources': <dynamic>[
            _push,
            <String, dynamic>{'directory': 'apps/web', 'state': 'refused', 'detail': 'no write access'},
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
        (_) => <String, dynamic>{
          'diff': '',
          'log': '',
          'outsideSources': <dynamic>['README.md'],
        },
      );
      expect((await (await connect()).review('default', 'fix')).outsideSources, <String>['README.md']);
    });
  });
}
