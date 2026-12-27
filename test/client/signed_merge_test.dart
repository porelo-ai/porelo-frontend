// Linux only: it stands the mock daemon on a unix socket, and on GitHub's Windows runner a test
// through it hung where no timeout could end it.
@Tags(<String>['linux'])
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_mock/mock_daemon.dart';

/// The merge a person's own Porelo signs, `SignedMergePrepare` and `SignedMergeMake`, over a real socket.
void main() {
  late MockDaemon daemon;

  setUp(() async {
    daemon = MockDaemon();
    await daemon.start();
  });

  tearDown(() => daemon.stop());

  Future<PoreloClient> connect({Duration answerWithin = const Duration(seconds: 30)}) => PoreloClient.connect(
    Backend(socketPath: daemon.socketPath, label: 'mock'),
    answerWithin: answerWithin,
  );

  final commit = 'a' * 40;
  final base = 'b' * 40;

  Map<String, dynamic> prepared() => <String, dynamic>{
    'preparation': 'p1',
    'address': 'https://forge.example.org/acme/api.git',
    'branch': 'trunk',
    'branchCommit': base,
    'commit': commit,
    'commits': <Object>[],
    'files': <Object>[],
    'diff': 'diff --git a/run b/run\nold mode 100644\nnew mode 100755\n',
    'message': 'Merge plan',
    'keys': <Map<String, dynamic>>[
      <String, dynamic>{'type': 'ssh-ed25519', 'fingerprint': 'SHA256:one', 'comment': '', 'configured': false},
      <String, dynamic>{'type': 'ssh-ed25519', 'fingerprint': 'SHA256:two', 'comment': 'me', 'configured': true},
    ],
  };

  // Harm: another commit is merged than the one shown, onto a branch that moved, or signed with another key.
  test('a merge is asked for by exactly what was prepared, and the key chosen', () async {
    final asked = <String, Map<String, dynamic>>{};
    daemon
      ..method('SignedMergePrepare', (parameters) {
        asked['prepare'] = parameters;
        return prepared();
      })
      ..method('SignedMergeMake', (parameters) {
        asked['make'] = parameters;
        return <String, dynamic>{'merge': 'c' * 40, 'branch': 'trunk'};
      });
    final client = await connect();

    final shown = await client.signedMergePrepare(
      'api',
      'plan',
      commit: commit,
      bundle: const <int>[1, 2, 255],
      address: 'https://forge.example.org/acme/api.git',
    );
    final made = await client.signedMergeMake(shown, fingerprint: shown.keys.last.fingerprint);

    expect(asked['prepare'], <String, dynamic>{
      'project': 'api',
      'name': 'plan',
      'commit': commit,
      'bundle': base64.encode(const <int>[1, 2, 255]),
      'address': 'https://forge.example.org/acme/api.git',
    });
    expect(asked['make'], <String, dynamic>{
      'preparation': 'p1',
      'commit': commit,
      'branchCommit': base,
      'fingerprint': 'SHA256:two',
    });
    expect(shown.diff, prepared()['diff']);
    expect([for (final key in shown.keys) key.configured], [false, true]);
    expect(made, (merge: 'c' * 40, branch: 'trunk'));
  });

  // Harm: the window gives a person up who is still at their key, and says nothing of a merge that is then pushed.
  test('making the merge outlasts a single call and the time a key is waited for', () async {
    daemon.method('SignedMergeMake', (parameters) async {
      await Future<void>.delayed(const Duration(seconds: 2));
      return <String, dynamic>{'merge': 'c' * 40, 'branch': 'trunk'};
    });
    final client = await connect(answerWithin: const Duration(seconds: 1));
    final shown = PreparedMerge(
      preparation: 'p1',
      address: '',
      branch: 'trunk',
      branchCommit: base,
      commit: commit,
      commits: const <ReviewCommit>[],
      files: const <ReviewFile>[],
      diff: '',
      message: '',
      keys: const <MergeKey>[],
    );

    expect((await client.signedMergeMake(shown, fingerprint: 'SHA256:two')).branch, 'trunk');
    expect(GateApi.signsWithin, greaterThan(const Duration(minutes: 2)));
  });

  // Harm: a refusal arrives as a bare name, and the person is not told which files conflict or what to do for a key.
  test('each refusal carries what the daemon sent with it', () async {
    Future<Object> refusedWith(String name, Map<String, dynamic> parameters) async {
      daemon.method('SignedMergePrepare', (_) => throw MockRefusal(name, parameters));
      try {
        await (await connect()).signedMergePrepare('api', 'plan', commit: commit, bundle: const <int>[], address: '');
      } on Object catch (error) {
        return error;
      }
      return 'answered';
    }

    expect(
      await refusedWith('MergeConflict', <String, dynamic>{
        'files': <String>['a b.yml'],
      }),
      isA<MergeConflict>().having((refusal) => refusal.files, 'files', ['a b.yml']),
    );
    expect(
      await refusedWith('MergeConflict', <String, dynamic>{
        'files': <Object>['a', 1],
      }),
      isA<MergeConflict>().having((refusal) => refusal.files, 'a list not readable whole', isNull),
    );
    expect(
      await refusedWith('MergeTooLarge', <String, dynamic>{'bytes': 9, 'limit': 4}),
      isA<MergeTooLarge>().having((refusal) => (refusal.bytes, refusal.limit), 'sizes', (9, 4)),
    );
    expect(
      await refusedWith('NotTheProjectsRepository', <String, dynamic>{'address': 'https://a', 'expected': 'https://b'}),
      isA<NotTheProjectsRepository>().having((refusal) => (refusal.address, refusal.expected), 'addresses', (
        'https://a',
        'https://b',
      )),
    );
    expect(
      await refusedWith('MergeCredentialMissing', <String, dynamic>{'outcome': 'MISSING', 'detail': 'sign in'}),
      isA<MergeCredentialMissing>().having((refusal) => (refusal.outcome, refusal.detail), 'why', (
        'MISSING',
        'sign in',
      )),
    );
    expect(
      await refusedWith('NoSigningKey', <String, dynamic>{'detail': 'load one'}),
      isA<NoSigningKey>().having((refusal) => refusal.detail, 'detail', 'load one'),
    );
    expect(
      await refusedWith('BranchMoved', <String, dynamic>{'branch': 'trunk', 'now': base}),
      isA<BranchMoved>()
          .having((refusal) => refusal.now, 'now', base)
          .having((refusal) => refusal.branch, 'branch', 'trunk'),
    );
    expect(
      await refusedWith('SigningFailed', <String, dynamic>{'detail': 'not in time'}),
      isA<SigningFailed>().having((refusal) => refusal.detail, 'detail', 'not in time'),
    );
    expect(
      await refusedWith('MergePushRefused', <String, dynamic>{'detail': 'protected'}),
      isA<MergePushRefused>().having((refusal) => refusal.detail, 'detail', 'protected'),
    );
    expect(await refusedWith('NoAuthor', const <String, dynamic>{}), isA<NoAuthor>());
    expect(await refusedWith('PreparationGone', const <String, dynamic>{}), isA<PreparationGone>());
    expect(await refusedWith('MovedSinceReview', <String, dynamic>{'now': base}), isA<MovedSinceReview>());
    expect(await refusedWith('AlreadyUpstream', <String, dynamic>{'name': 'plan'}), isA<AlreadyUpstream>());
  });

  // Harm: a Porelo without the call reads as one that refused, and the way with git is never shown.
  test('a Porelo without the call says so', () async {
    await expectLater(
      (await connect()).signedMergePrepare('api', 'plan', commit: commit, bundle: const <int>[], address: ''),
      throwsA(isA<FeatureNotSupported>()),
    );
  });
}
