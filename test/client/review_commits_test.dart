// Linux only: it stands the mock daemon on a unix socket, and on GitHub's Windows runner a test
// through it hung where no timeout could end it.
@Tags(<String>['linux'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/gate.dart' as contract;
import 'package:porelo_contracts_wire/wire.dart' show BrokenAnswer;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_mock/mock_daemon.dart';

import '../support/said.dart';

/// Who made a waiting push and its trailer, as `Pending` and `Review` report them.
void main() {
  late MockDaemon daemon;

  setUp(() async {
    daemon = MockDaemon();
    await daemon.start();
  });

  tearDown(() => daemon.stop());

  Future<PoreloClient> connect() => PoreloClient.connect(Backend(socketPath: daemon.socketPath, label: 'mock'));

  // The harm: what an older machine does not report reads as no trailer at all, which a check
  // could then judge.
  test('a machine older than the makers leaves them absent, never empty', () async {
    daemon.method(
      'Review',
      (_) => said(contract.ReviewAnswer.fromJson, <String, dynamic>{'diff': '', 'log': ''}).toJson(),
    );
    final push = PendingPush.from(
      said(contract.PendingPush.fromJson, const <String, dynamic>{'name': 'migrate', 'commit': 'abc'}),
    );

    final review = await (await connect()).review('checkout', 'migrate');

    expect(review.commits, isNull);
    expect((push.author, push.committer, push.trailers), (null, null, null));
  });

  test('the makers of each commit are read field by field, an unknown field passed over', () async {
    daemon.method(
      'Review',
      (_) => said(contract.ReviewAnswer.fromJson, <String, dynamic>{
        'diff': '',
        'log': '',
        'commits': <Map<String, dynamic>>[
          <String, dynamic>{
            'commit': '9a3c1f2e4b5d6a7c8e9f0a1b2c3d4e5f6a7b8c9d',
            'subject': 'Round to the nearest penny',
            'author': 'An Agent <agent@example.org>',
            'committer': 'A Person <person@example.org>',
            'trailers': <String>['Assisted-by: Claude Code, claude-opus-5-5'],
            'message': 'a field this build does not know',
          },
        ],
      }).toJson(),
    );

    final commit = (await (await connect()).review('checkout', 'migrate')).commits!.single;

    expect(commit.commit, '9a3c1f2e4b5d6a7c8e9f0a1b2c3d4e5f6a7b8c9d');
    expect(commit.author, 'An Agent <agent@example.org>');
    expect(commit.committer, 'A Person <person@example.org>');
    expect(commit.trailers, <String>['Assisted-by: Claude Code, claude-opus-5-5']);
  });

  // The harm: a parser that drops what it cannot read leaves a shorter list, and the Co-Authored-By
  // it dropped is then checked as absent.
  test('an author or a trailer that is no text refuses the answer as a whole', () {
    const trailers = <Object?>['Assisted-by: Claude Code, claude-opus-5-5', null];
    for (final read in <Object? Function()>[
      () => said(contract.PendingPush.fromJson, const <String, dynamic>{'name': 'migrate', 'author': 7}),
      () => said(contract.PendingPush.fromJson, const <String, dynamic>{'name': 'migrate', 'trailers': trailers}),
      () => said(contract.ReviewCommit.fromJson, const <String, dynamic>{'commit': 'abc', 'trailers': trailers}),
      () => said(contract.ReviewAnswer.fromJson, const <String, dynamic>{
        'commits': <Object?>[
          <String, dynamic>{'commit': 'abc'},
          'no commit',
        ],
      }),
      () => said(contract.ReviewAnswer.fromJson, const <String, dynamic>{'commits': 'no list'}),
    ]) {
      expect(read, throwsA(isA<BrokenAnswer>()));
    }
  });

  // The harm: the makers are lost when a push is placed in its repository, and read as unreported.
  test('the makers stay with a push placed in its repository', () {
    final push = PendingPush.from(
      said(contract.PendingPush.fromJson, const <String, dynamic>{
        'name': 'migrate',
        'author': 'An Agent <agent@example.org>',
        'committer': 'A Person <person@example.org>',
        'trailers': <String>['Assisted-by: Claude Code, claude-opus-5-5'],
      }),
    ).inRepository('payments-api');

    expect(push.author, 'An Agent <agent@example.org>');
    expect(push.committer, 'A Person <person@example.org>');
    expect(push.trailers, <String>['Assisted-by: Claude Code, claude-opus-5-5']);
  });

  // The harm: a message the machine could not match to its commit reads as one with no co-author,
  // and the check passes on it.
  test('an empty message is no message, for a waiting push and for each commit', () {
    final push = PendingPush.from(
      said(contract.PendingPush.fromJson, const <String, dynamic>{'name': 'migrate', 'commit': 'abc', 'message': ''}),
    );
    final commit = ReviewCommit.from(
      said(contract.ReviewCommit.fromJson, const <String, dynamic>{'commit': 'abc', 'subject': 's', 'message': ''}),
    );
    final whole = ReviewCommit.from(
      said(contract.ReviewCommit.fromJson, const <String, dynamic>{'commit': 'abc', 'subject': 's', 'message': 's\n'}),
    );

    expect((push.message, commit.message), (null, null));
    expect(whole.message, 's\n');
  });
}
