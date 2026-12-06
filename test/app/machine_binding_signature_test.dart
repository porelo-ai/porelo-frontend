import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/machine_binding.dart';
import 'package:porelo_frontend/src/app/project_workspace.dart';

import '../features/support/world.dart';

/// Holds the binding to handing the workspace the machine's own signature check, through the fakes the feature tests
/// use: the fake workspace asks the check it is given and goes on only on the fake machine's answer.
void main() {
  const person = SigningKey(publicKey: 'ssh-ed25519 AAAAperson person@here', fingerprint: 'SHA256:person', comment: '');
  const change = PendingPush(name: 'plan', commit: 'c0ffee', subject: 'Plan', waiting: 'a minute', at: '');

  Future<(MachineBinding, FakeBackend, FakeWorkspace)> reviewed() async {
    final machine = FakeBackend(const <Task>[]);
    final workspace = FakeWorkspace()..onTheForge = 'project:\n  name: "demo"\n  security_class: "guarded"\n';
    final binding = MachineBinding(FakeForge(), workspace, machine, machineName: 'vm', login: 'person');
    addTearDown(binding.dispose);
    await binding.review(change);
    expect(binding.problem, isNull);
    return (binding, machine, workspace);
  }

  // Harm: a merge pushed on a check that is not the machine's, one that never asked the machine whether the commit is
  // signed with the person's key.
  test('a merge asks the machine to check the signature, with the person as the one allowed signer', () async {
    final (binding, machine, workspace) = await reviewed();

    await binding.merge(change, person);

    expect(binding.problem, isNull);
    expect(machine.signatureChecks.single.allowedSigners, ['person namespaces="git" ssh-ed25519 AAAAperson']);
    expect(workspace.merges.single, (name: 'plan', fingerprint: 'SHA256:person'));
  });

  // Harm: a commit the machine says is not signed as asked is pushed all the same, or the person is not told.
  test('a signature the machine refuses pushes nothing and says so', () async {
    final (binding, machine, workspace) = await reviewed();
    machine.signatureRefused = const VarlinkException('org.fuin.porelo.Gate1.CommitSignatureRefused', {
      'reason': 'NOT_SIGNED',
    });

    await binding.merge(change, person);

    expect(machine.signatureChecks, hasLength(1));
    expect(workspace.merges, isEmpty);
    expect(binding.problem, contains('nothing was pushed'));
  });

  test('the fake workspace takes no answer but the fake machine\'s', () async {
    final workspace = FakeWorkspace();
    Future<({String fingerprint, String principal})> elsewhere(List<int> commit, List<String> signers) async =>
        (fingerprint: 'SHA256:person', principal: 'somebody else');

    await expectLater(
      workspace.mergeAndPush('plan', 'Take it', person, login: 'person', check: elsewhere),
      throwsStateError,
    );
    await expectLater(workspace.commitAndPush('Write it', person, login: 'person', check: elsewhere), throwsStateError);
    expect(workspace.merges, isEmpty);
    expect(workspace.commits, isEmpty);
  });
}
