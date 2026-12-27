import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/common.dart' as contract;
import 'package:porelo_contracts_daemon/gate.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/gate.dart';

import '../features/support/world.dart';
import '../support/said.dart' as answers;

/// A waiting push larger than the machine reads for a review: said as that, never forwarded, and still rejected.
void main() {
  final project = Project.from(
    answers.said(contract.Project.fromJson, const <String, dynamic>{
      'name': 'checkout',
      'file': '/srv/checkout/project.yml',
    }),
  );
  const waits = '9a3c1f2e4b5d6a7c8e9f0a1b2c3d4e5f6a7b8c9d';
  const limit = 64 * 1024 * 1024;
  const refusal = DaemonRefusal('PushTooLarge', <String, dynamic>{'name': 'fix', 'commit': waits, 'limit': limit});

  Future<Gate> lookingAtIt(FakeBackend backend) async {
    backend.theGate = GateState.from(
      answers.said(contract.PendingAnswer.fromJson, const <String, dynamic>{
        'mirror': '/srv/checkout/.porelo/mirror',
        'mode': 'gatekeeping',
        'seededFrom': '',
        'pending': <Map<String, dynamic>>[
          <String, dynamic>{'name': 'fix', 'commit': waits, 'subject': 'Add the recordings', 'waiting': '4 minutes'},
          <String, dynamic>{'name': 'other', 'commit': waits, 'subject': 'Another', 'waiting': '1 minute'},
        ],
      }),
    );
    final gate = Gate();
    await gate.lookAt(backend, project);
    await gate.look(backend, gate.waiting.first);
    return gate;
  }

  // Harm: a push nobody can review can not be rejected either, and waits forever.
  test('a push whose review is refused for its size is rejected at the commit the machine named', () async {
    final backend = _TooLarge(refusal, atReview: true);
    final gate = await lookingAtIt(backend);

    expect(gate.problem, isNull, reason: 'it is an answer, not a failure');
    expect(gate.forwardRefused, contains('too large to review'));

    await gate.reject(backend);

    expect(backend.rejectedCommits, <String>[waits]);
  });

  // Harm: a person who judged one commit drops another one they never saw.
  test('another commit than the one listed is read again from the list before it can be rejected', () async {
    const newer = '5d1f0c3b7a9e2468ace013579bdf02468ace0135';
    final backend = _TooLarge(
      const DaemonRefusal('PushTooLarge', <String, dynamic>{'name': 'fix', 'commit': newer, 'limit': limit}),
      atReview: true,
    );
    final gate = await lookingAtIt(backend);
    // The list still names the older commit, so nothing says what the newer one is.
    expect(gate.droppable, isNull);
    await gate.reject(backend);
    expect(backend.rejectedCommits, isEmpty);

    backend.theGate = GateState.from(
      answers.said(contract.PendingAnswer.fromJson, const <String, dynamic>{
        'mode': 'gatekeeping',
        'pending': <Map<String, dynamic>>[
          <String, dynamic>{'name': 'fix', 'commit': newer, 'subject': 'Add more recordings', 'waiting': '1 minute'},
        ],
      }),
    );
    await gate.look(backend, gate.waiting.first);

    expect(gate.looking!.subject, 'Add more recordings');
    expect(gate.problem, contains('moved'));
    await gate.reject(backend);
    expect(backend.rejectedCommits, <String>[newer]);
  });

  // Harm: a drop of something the machine never named.
  test('without a commit in the refusal nothing is rejected', () async {
    final backend = _TooLarge(
      const DaemonRefusal('PushTooLarge', <String, dynamic>{'name': 'fix', 'limit': limit}),
      atReview: true,
    );
    final gate = await lookingAtIt(backend);

    await gate.reject(backend);

    expect(backend.rejectedCommits, isEmpty);
  });

  // Harm: the part read before is taken for the whole push, and forwarded.
  for (final part in <String>['files', 'diff']) {
    test('a page of the $part refused for the size leaves nothing to forward, and the push is rejected', () async {
      final backend = _TooLarge(refusal, atPageOf: part);
      final gate = await lookingAtIt(backend);
      if (part == 'diff') {
        expect(gate.forwardRefused, isNull, reason: 'the review itself was read');
        await gate.readMoreDiff(backend);
      }

      expect(gate.problem, isNull);
      expect(gate.diff, isEmpty);
      expect(gate.forwardRefused, contains('too large to review'));

      await gate.reject(backend);

      expect(backend.rejectedCommits, <String>[waits]);
    });
  }

  // Harm: an approval the machine refused for the size reads as a bare name, or the forward is offered again.
  test('an approval refused for the size says so with the limit and offers no second forward', () async {
    final backend = _TooLarge(refusal, atApproval: true);
    final gate = await lookingAtIt(backend);

    final answer = await gate.approve(backend, 'main', machine: 'saturn');

    expect(answer.forwarded, isFalse);
    expect(answer.said, allOf(contains('was not forwarded'), contains('too large to review'), contains('64 MiB')));
    expect(gate.forwardRefused, contains('too large to review'));
  });

  // Harm: the refusal of one push is shown over another one's review.
  test('an approval refused for the size leaves the review of another push opened meanwhile', () async {
    final backend = _TooLarge(refusal, atApproval: true);
    final gate = await lookingAtIt(backend);
    final other = gate.waiting.last;

    final approving = gate.approve(backend, 'main', machine: 'saturn');
    await gate.look(backend, other);
    await approving;

    expect(gate.looking, same(other));
    expect(gate.forwardRefused, isNull);
  });
}

/// A machine that refuses a push for its size at the calls named.
class _TooLarge extends FakeBackend {
  _TooLarge(this.refusal, {this.atReview = false, this.atPageOf, this.atApproval = false}) : super(<Task>[]);

  final DaemonRefusal refusal;
  final bool atReview;
  final String? atPageOf;
  final bool atApproval;

  @override
  Future<PushReview> reviewOf(
    String projectFile,
    String name, {
    String? against,
    String? repository,
    bool? ignoreLineEndings,
  }) async {
    if (atReview) throw refusal;
    if (atPageOf == null) {
      return super.reviewOf(
        projectFile,
        name,
        against: against,
        repository: repository,
        ignoreLineEndings: ignoreLineEndings,
      );
    }
    return PushReview(
      commit: '9a3c1f2e4b5d6a7c8e9f0a1b2c3d4e5f6a7b8c9d',
      files: const <ReviewFile>[],
      diff: 'diff --git a/a b/a\n',
      paged: ReviewPaged(
        files: atPageOf == 'files' ? 1 : 0,
        commits: 0,
        logBytes: 0,
        diffBytes: 40,
        base: '',
        filesNext: atPageOf == 'files' ? 1 : null,
        diffNext: 19,
      ),
    );
  }

  @override
  Future<ReviewPage> reviewPageOf(
    String projectFile,
    String name, {
    String? repository,
    required String commit,
    required String against,
    required bool ignoreLineEndings,
    required String part,
    required int from,
  }) async => throw refusal;

  @override
  Future<ForwardedPush> approve(
    String projectFile,
    String name,
    String? branch, {
    String? repository,
    String? commit,
  }) async => throw refusal;
}
