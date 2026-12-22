import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/common.dart' as contract;
import 'package:porelo_contracts_daemon/gate.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/gate.dart';

import '../features/support/world.dart';
import '../support/said.dart' as answers;

/// A drop at the gate names the commit the person reviewed, and one the machine refuses as replaced drops nothing.
void main() {
  final project = Project.from(
    answers.said(contract.Project.fromJson, const <String, dynamic>{
      'name': 'checkout',
      'file': '/srv/checkout/project.yml',
    }),
  );
  const reviewed = '9a3c1f2e4b5d6a7c8e9f0a1b2c3d4e5f6a7b8c9d';
  const newer = '5d1f0c3b7a9e2468ace013579bdf02468ace0135';

  /// A gate looking at the one push `fix` of [commit], its review read, on [backend].
  Future<Gate> lookingAtAPush(FakeBackend backend, {String commit = reviewed}) async {
    backend.theGate = GateState.from(
      answers.said(contract.PendingAnswer.fromJson, <String, dynamic>{
        'mirror': '/srv/checkout/.porelo/mirror',
        'mode': 'gatekeeping',
        'seededFrom': '',
        'pending': <Map<String, dynamic>>[
          <String, dynamic>{
            'name': 'fix',
            'commit': commit,
            'subject': 'Round to the nearest penny',
            'waiting': '4 minutes',
            'at': '2026-01-02T03:00:00Z',
          },
        ],
      }),
    );
    final gate = Gate();
    await gate.lookAt(backend, project);
    await gate.look(backend, gate.waiting.single);
    return gate;
  }

  // Harm: the machine cannot tell which commit the person decided on, and drops one pushed after the review.
  test('a drop names the commit the review was of', () async {
    final backend = FakeBackend(<Task>[]);
    final gate = await lookingAtAPush(backend);
    expect(gate.reviewed, reviewed, reason: 'the review names the commit it is of');

    await gate.reject(backend);

    expect(backend.rejections, <String>['fix']);
    expect(backend.rejectedCommits, <String>[reviewed]);
  });

  // Harm: a push in a repository with SHA-256 ids can never be dropped, as if its review named no commit.
  test('a drop names a reviewed commit of 64 digits', () async {
    const long = '9a3c1f2e4b5d6a7c8e9f0a1b2c3d4e5f6a7b8c9d0e1f2a3b4c5d6e7f8a9b0c1d';
    final backend = FakeBackend(<Task>[]);
    final gate = await lookingAtAPush(backend, commit: long);

    await gate.reject(backend);

    expect(gate.problem, isNull);
    expect(backend.rejectedCommits, <String>[long]);
  });

  // Harm: a newer push is said to be dropped, or the person decides again on the old review.
  test('a drop refused because a newer push waits says what waits now, drops nothing and reads it again', () async {
    final backend = _NewerWaits(<Task>[], now: newer);
    final gate = await lookingAtAPush(backend);
    final asked = backend.gateAskedIn.length;

    final said = await gate.reject(backend);

    expect(
      said,
      'fix changed since you reviewed it: you read 9a3c1f2, and it holds 5d1f0c3 now. Nothing was dropped. '
      'Open it again and review what it holds now.',
    );
    expect(said, isNot(contains('Round to the nearest penny was dropped')));
    expect(gate.looking, isNull, reason: 'the old review is no longer the one decided on');
    expect(backend.gateAskedIn.length, greaterThan(asked), reason: 'what waits is read again');
  });

  // Harm: a push gone meanwhile is said to have been dropped by the person.
  test('a drop refused with nothing waiting any more says so and drops nothing', () async {
    final backend = _NewerWaits(<Task>[]);
    final gate = await lookingAtAPush(backend);

    final said = await gate.reject(backend);

    expect(said, 'fix changed since you reviewed it, and nothing waits under its name any more. Nothing was dropped.');
  });
}

/// A machine that refuses every drop because another push waits under its name now, or none at all.
class _NewerWaits extends FakeBackend {
  _NewerWaits(super.tasks, {this.now});

  final String? now;

  @override
  Future<({bool? told, String? endUnkept})> reject(
    String projectFile,
    String name, {
    required String reviewed,
    String? repository,
    String? reason,
  }) async => throw DaemonRefusal('NewerPushWaits', <String, dynamic>{'name': name, 'reviewed': reviewed, 'now': ?now});
}
