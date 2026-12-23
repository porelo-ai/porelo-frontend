import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/common.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart' show MakesSignedMerges;
import 'package:porelo_frontend/src/app/waiting_changes.dart';

import '../features/support/world.dart';
import '../support/said.dart';

const _address = 'https://forge.example.org/acme/api.git';
final _first = 'a' * 40;
final _second = 'c' * 40;

PendingPush _push(String name, String commit) => PendingPush(
  name: name,
  commit: commit,
  subject: 'Plan $name',
  waiting: 'a minute',
  at: '',
  fetch: 'git fetch ssh://agent@vm/home/agent/api.git refs/porelo/incoming/$name:refs/remotes/porelo/$name',
);

GateState _gate(List<PendingPush> pending) =>
    GateState(mirror: '', mode: 'gatekeeping', seededFrom: '', pending: pending);

void main() {
  late FakeBackend vm;
  late FakeBackend here;
  late WaitingChanges changes;
  late SignsHere signs;
  var closed = false;

  setUp(() async {
    closed = false;
    vm = FakeBackend(const <Task>[])
      ..theProjectsItHas = <Project>[
        Project.from(
          said(contract.Project.fromJson, <String, dynamic>{
            'name': 'api',
            'repositories': <Map<String, dynamic>>[
              <String, dynamic>{'name': 'config', 'upstream': 'git@forge.example.org:acme/api.git', 'own': true},
            ],
          }),
        ),
      ]
      ..theGate = _gate(<PendingPush>[_push('plan', _first), _push('other', _second)]);
    vm.sources.defaults[_address] = 'trunk';
    here = FakeBackend(const <Task>[])..mergeBranch = 'trunk';
    signs = (backend: here, whyNot: '');
    changes = WaitingChanges(
      waiting: vm,
      machineName: 'vm',
      reach: (login: 'me@vm', sshConfig: null, whyNot: null),
      here: () => signs,
      address: _address,
    );
    await changes.load();
    expect(changes.problem, isNull);
  });

  // The one test that closes it does so itself.
  tearDown(() {
    if (!closed) changes.dispose();
  });

  PendingPush change(String name) => changes.changes!.firstWhere((each) => each.name == name);

  test('a change read here is signed as shown, pushed once, and cleared at its machine', () async {
    await changes.read(change('plan'));
    final shown = changes.step! as MergeShown;
    expect(shown.key?.fingerprint, 'SHA256:person');
    expect(here.mergesPrepared.single, (project: 'api', name: 'plan', commit: _first, address: _address));

    await changes.take();

    expect(here.mergesAsked.single, (
      preparation: 'p1',
      commit: _first,
      branchCommit: 'b' * 40,
      fingerprint: 'SHA256:person',
    ));
    expect(vm.landedAsked, <Object>[(name: 'plan', branch: 'trunk')]);
    expect([for (final each in changes.changes!) each.name], ['other']);
    expect(changes.step, isNull);
  });

  // Harm: a change pushed again after the list was read is signed as the one the person saw.
  test('a change that moved is not signed, and the next reading is of what waits now', () async {
    final listed = change('plan');
    vm.theGate = _gate(<PendingPush>[_push('plan', _second)]);

    await changes.read(listed);

    expect(changes.step, isA<MergeRefused>());
    await changes.take();
    expect(here.mergesAsked, isEmpty);
    await changes.read(change('plan'));
    expect((changes.step! as MergeShown).prepared.commit, _second);
  });

  // Harm: a change pushed again while the person read it is signed and pushed as it was, beside what waits now.
  test('a change that moved after it was read is not signed, nor one its machine cannot be asked about', () async {
    for (final (now, words) in <(List<PendingPush>, String)>[
      (<PendingPush>[_push('plan', _second)], _second),
      (<PendingPush>[_push('other', _second)], 'no longer waits'),
    ]) {
      vm.theGate = _gate(<PendingPush>[_push('plan', _first)]);
      await changes.load();
      await changes.read(change('plan'));
      expect(changes.step, isA<MergeShown>());
      vm.theGate = _gate(now);

      await changes.take();

      expect(here.mergesAsked, isEmpty);
      expect((changes.step! as MergeRefused).said, contains(words));
    }
    vm.theGate = _gate(<PendingPush>[_push('plan', _first)]);
    await changes.load();
    await changes.read(change('plan'));
    vm.theProjectsItHas = <Project>[];

    await changes.take();

    expect(here.mergesAsked, isEmpty);
    expect((changes.step! as MergeRefused).said, contains('nothing was signed'));
    expect(vm.landedAsked, isEmpty);
  });

  // Harm: this computer's answer about another commit is shown under the change, and signed.
  test('an answer about another commit than the one asked is not shown', () async {
    signs = (backend: _AnswersAnother(here), whyNot: '');
    await changes.read(change('plan'));
    expect(changes.step, isA<MergeRefused>());
  });

  // Harm: work somebody pushed after the diff was read goes under a merge nobody looked at.
  test('a branch that moved after it was read is not signed over, and has to be read again', () async {
    await changes.read(change('plan'));
    here.mergeBranchAt = 'e' * 40;

    await changes.take();
    await changes.take();

    expect(here.mergesPushed, isEmpty);
    expect(here.mergesAsked, hasLength(1), reason: 'nothing is made again unseen');
    expect(vm.landedAsked, isEmpty, reason: 'nothing was pushed, so nothing is told');
    expect(changes.step, isA<MergeRefused>());
    await changes.read(change('plan'));
    expect((changes.step! as MergeShown).prepared.branchCommit, 'e' * 40);
  });

  // Harm: a double press, or a press while the key waits, has the merge made twice.
  test('one merge is made however often it is pressed', () async {
    await changes.read(change('plan'));
    here.makeHeld = Completer<void>();
    final first = changes.take();
    final again = changes.take();
    final read = changes.read(change('other'));
    expect(changes.busy, isTrue);
    await pumpEventQueue();
    expect(changes.signing, isTrue);
    here.makeHeld!.complete();
    await Future.wait(<Future<void>>[first, again, read]);
    expect(here.mergesAsked, hasLength(1));
    expect(here.mergesPrepared, hasLength(1));
  });

  // Harm: the answer is lost, the person signs again, and the project gets the change twice; or is told it failed.
  test('a lost answer is asked of the machine first, and no second merge is made', () async {
    here
      ..makeFails = const Disconnected('gone', reason: DisconnectionReason.timedOut)
      ..pushesAllTheSame = true;
    vm.landedFails = const Disconnected('gone');
    await changes.read(change('plan'));

    await changes.take();

    expect(changes.step, isA<MergeStillListed>().having((step) => step.by, 'by', PushedBy.perhaps));
    // While the machine cannot say whether it landed, nothing is prepared anew.
    await changes.read(change('plan'));
    expect(here.mergesPrepared, hasLength(1));
    expect(vm.landedAsked, hasLength(2));
    vm.landedFails = null;
    await changes.read(change('plan'));
    expect(here.mergesPrepared, hasLength(1));
    expect(here.mergesPushed, [_first]);
    expect([for (final each in changes.changes!) each.name], ['other']);
  });

  // Harm: a merge nobody pushed is said to be, and the change can never be taken.
  test('a lost answer whose merge did not land can be read anew', () async {
    here.makeFails = const Disconnected('gone');
    vm.itLands = false;
    await changes.read(change('plan'));
    await changes.take();
    expect(changes.step, isA<MergeStillListed>());

    await changes.read(change('plan'));

    expect(changes.step, isA<MergeShown>());
    expect(vm.landedAsked, hasLength(2));
  });

  // Harm: a merge that is pushed and still listed is offered to be signed again.
  test('a pushed merge still listed is asked of the machine again and never made again', () async {
    vm.itLands = false;
    await changes.read(change('plan'));
    await changes.take();
    expect(changes.step, isA<MergeStillListed>().having((step) => step.by, 'by', PushedBy.porelo));
    expect(changes.canBeRead(change('plan')), isFalse);
    await changes.read(change('plan'));
    expect(here.mergesPrepared, hasLength(1));

    vm.itLands = true;
    await changes.saidPushed(change('plan'));

    expect(here.mergesPushed, hasLength(1));
    expect([for (final each in changes.changes!) each.name], ['other']);
  });

  // Harm: after the dialog was opened again, a merge pushed before is signed a second time.
  test('a change the branch holds already offers to ask the machine, not to sign', () async {
    here.mergesPushed.add(_first);
    await changes.read(change('plan'));
    expect(changes.step, isA<MergeStillListed>());
    expect(vm.landedAsked, isEmpty, reason: 'the person says that it is pushed');
    await changes.saidPushed(change('plan'));
    expect(vm.landedAsked, <Object>[(name: 'plan', branch: 'trunk')]);
  });

  // Harm: the machine is told a change landed that was refused, never signed or never pushed.
  test('no refusal of a merge is told to the machine as landed', () async {
    for (final name in <String>['SigningFailed', 'MergePushRefused', 'PreparationGone', 'MergeCredentialMissing']) {
      here.makeFails = SignedMergeRefusal.typed(DaemonRefusal(name, const <String, dynamic>{'detail': 'said so'}));
      await changes.read(change('plan'));
      await changes.take();
      expect(changes.step, isA<MergeRefused>(), reason: name);
      expect(changes.canBeRead(change('plan')), isTrue, reason: name);
    }
    expect(vm.landedAsked, isEmpty);
  });

  // Harm: signing is offered where nothing can sign, or the person is left without a way.
  test('without a key, a Porelo or the size for it, the way is git and nothing is signed', () async {
    Future<void> isByHand(String why) async {
      await changes.read(change('plan'));
      expect(changes.step, isA<MergeByHand>().having((step) => step.branch, 'branch', 'trunk'), reason: why);
      await changes.take();
      expect(here.mergesAsked, isEmpty, reason: why);
    }

    here.prepareFails = NoSigningKey(const DaemonRefusal('NoSigningKey', <String, dynamic>{'detail': 'load one'}));
    await isByHand('no key');
    expect((changes.step! as MergeByHand).why, contains('load one'));
    here.prepareFails = MergeTooLarge(const DaemonRefusal('MergeTooLarge'));
    await isByHand('too large to show');
    here.prepareFails = const FeatureNotSupported('SignedMergePrepare');
    await isByHand('an older Porelo');
    here
      ..prepareFails = null
      ..mergeKeys = const <MergeKey>[];
    await isByHand('an answer that names no key');
    vm.bundleFails = BundleTooLarge(const DaemonRefusal('BundleTooLarge'));
    await isByHand('too large to hand over');
    vm.bundleFails = null;
    signs = (backend: null, whyNot: 'No Porelo answers on this computer.');
    await isByHand('no Porelo here');
  });

  // Harm: a change nobody can review is offered for a merge by hand, or its refusal reads as a bare name.
  test('a change too large to review says so with the limit, and no way to merge it is offered', () async {
    vm.bundleFails = const DaemonRefusal('PushTooLarge', <String, dynamic>{'name': 'plan', 'limit': 64 * 1024 * 1024});

    await changes.read(change('plan'));

    expect(
      changes.step,
      isA<MergeRefused>().having(
        (step) => step.said,
        'said',
        allOf(contains('too large to review'), contains('64 MiB')),
      ),
    );
    expect(here.mergesAsked, isEmpty);
  });

  // Harm: the person signs with a key they never chose.
  test('a key git does not sign with is chosen by the person where there are several', () async {
    const one = MergeKey(type: 'ssh-ed25519', fingerprint: 'SHA256:one', comment: '', configured: false);
    const two = MergeKey(type: 'ssh-ed25519', fingerprint: 'SHA256:two', comment: '', configured: false);
    here.mergeKeys = const <MergeKey>[one, two];
    await changes.read(change('plan'));
    await changes.take();
    expect(here.mergesAsked, isEmpty);
    changes.choose(two);
    await changes.take();
    expect(here.mergesAsked.single.fingerprint, 'SHA256:two');
  });

  // Harm: a branch is guessed, and a merge goes onto one nobody named or is looked for on another.
  test('a default branch the machine does not say is asked of the person', () async {
    vm.sources.defaults.clear();
    signs = (backend: null, whyNot: 'none');
    await changes.read(change('plan'));
    expect(changes.step, isA<MergeByHand>().having((step) => step.branch, 'branch', isNull));
    changes.nameTheBranch('-f');
    expect(changes.step, isA<MergeByHand>().having((step) => step.branch, 'branch', isNull));
    changes.nameTheBranch('release');
    await changes.saidPushed(change('plan'), branch: 'release');
    expect(vm.landedAsked, <Object>[(name: 'plan', branch: 'release')]);

    await changes.saidPushed(change('other'));
    expect(changes.step, isA<MergeBranchAsked>());
    expect(vm.landedAsked, hasLength(1));
  });

  // Harm: a dialog closed while its machine answered goes on to have a merge prepared, or speaks to a page gone.
  test('an answer that comes after it was closed leads to nothing', () async {
    vm.bundleHeld = Completer<void>();
    final reading = changes.read(change('plan'));
    await pumpEventQueue();
    changes.dispose();
    closed = true;
    vm.bundleHeld!.complete();
    await reading;
    expect(here.mergesPrepared, isEmpty);
    expect(changes.step, isNot(isA<MergeShown>()));
  });

  // Harm: the changes of another project are listed under this repository.
  test('a repository no project of the machine is of lists nothing and says so', () async {
    final elsewhere = WaitingChanges(
      waiting: vm,
      machineName: 'vm',
      reach: (login: null, sshConfig: null, whyNot: 'no ssh'),
      here: () => signs,
      address: 'https://forge.example.org/acme/web.git',
    );
    addTearDown(elsewhere.dispose);
    await elsewhere.load();
    expect(elsewhere.changes, isNull);
    expect(elsewhere.problem, contains('nothing waits there'));
  });
}

/// A Porelo that prepares another commit than the one it was asked for.
class _AnswersAnother implements MakesSignedMerges {
  _AnswersAnother(this._to);

  final FakeBackend _to;

  @override
  Future<PreparedMerge> signedMergePrepare(
    String project,
    String name, {
    required String commit,
    required List<int> bundle,
    required String address,
  }) => _to.signedMergePrepare(project, name, commit: _second, bundle: _second.codeUnits, address: address);

  @override
  Future<({String merge, String branch})> signedMergeMake(PreparedMerge prepared, {required String fingerprint}) =>
      _to.signedMergeMake(prepared, fingerprint: fingerprint);
}
