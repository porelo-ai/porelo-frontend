import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/gate.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/push_approval.dart';
import 'package:porelo_frontend/src/app/settings.dart';

import '../features/support/world.dart';

/// A settings store that refuses to be written once [failing] is set, as a full disk does.
class _FailingStore extends MemorySettingsStore {
  bool failing = false;

  @override
  Future<void> write(Map<String, Object?> values) async {
    if (failing) throw const FileSystemException('No space left on device', '/home/person/.config/porelo');
    await super.write(values);
  }
}

typedef _Open = ({
  FakeBackend backend,
  Settings settings,
  _FailingStore store,
  Machines machines,
  Machine owner,
  FleetModel fleet,
  Gate gate,
  PushApproval approval,
});

/// One machine whose gate shows the push `migrate` of `checkout`, read whole and ready to be forwarded; its task
/// carries [forgeBranch] where one is given, and [machine] makes the machine from its tasks where given.
Future<_Open> _open({String? forgeBranch, FakeBackend Function(List<Task> tasks)? machine}) async {
  final backend = (machine ?? FakeBackend.new)(<Task>[
    for (final task in World.work)
      if (forgeBranch != null && task.task == 'migrate')
        Task.from(<String, dynamic>{...wire(task), 'forgeBranch': forgeBranch})
      else
        task,
  ])..nodeId = 'here';
  final store = _FailingStore();
  final settings = Settings(store);
  await settings.load();
  final machines = Machines(settings, reach: (_) => backend, tunnels: FakeTunnels());
  final owner = machines.current;
  final fleet = machines.of(owner);
  await fleet.untilAsked();
  await pumpEventQueue();
  final gate = Gate();
  await gate.lookAt(fleet.backend, backend.theProjectsItHas.firstWhere((project) => project.name == 'checkout'));
  await gate.look(fleet.backend, gate.waiting.single);
  addTearDown(() {
    gate.dispose();
    machines.dispose();
    settings.dispose();
  });
  return (
    backend: backend,
    settings: settings,
    store: store,
    machines: machines,
    owner: owner,
    fleet: fleet,
    gate: gate,
    approval: PushApproval(gate: gate, settings: settings, machines: machines),
  );
}

/// A machine that refuses every drop, as a daemon does that lost the push meanwhile.
class _RefusesTheDrop extends FakeBackend {
  _RefusesTheDrop(super.tasks);

  @override
  Future<({bool? told, String? endUnkept})> reject(
    String projectFile,
    String name, {
    String? repository,
    String? reason,
  }) async => throw const VarlinkException('org.fuin.porelo.Tasks1.NoSuchPush', <String, dynamic>{});
}

/// What the forge lists for the push's repository.
const OfferedBranches _offered = (branches: <String>['main', 'porelo/migrate'], defaultBranch: 'main');

/// Another push than the one shown, as a second waiting ref of the same gate.
final _another = PendingPush.from(const <String, dynamic>{
  'name': 'shell',
  'commit': '0b1c2d3e4f5a6b7c8d9e0f1a2b3c4d5e6f7a8b9c',
  'subject': 'Another push',
  'waiting': '1 minute',
  'at': '2026-09-07T14:20:00Z',
});

/// Answers the forward of [o] with each step recorded in [log]: the branches read, the question with what it
/// offered first, and every word said. [whileReading] and [whileAsking] run inside those waits; [answer] is the
/// branch the person names.
Future<String?> _approve(
  _Open o,
  List<String> log, {
  String? answer = 'porelo/migrate',
  void Function()? whileReading,
  void Function()? whileAsking,
  bool Function()? stillOn,
}) => o.approval.approve(
  o.owner,
  fleet: o.fleet,
  stillOn: stillOn ?? () => true,
  branchesFor: (push) async {
    log.add('branches of ${push.name}');
    whileReading?.call();
    return _offered;
  },
  askWhichBranch: (push, offered, first) async {
    log.add('ask ${push.name} among ${offered?.branches.join(',')}, first "${first.branch}" (${first.source})');
    whileAsking?.call();
    return answer;
  },
  say: (words) => log.add('say $words'),
);

String? _kept(_Open o) => o.settings.lastForwardedBranch(o.owner.name, 'checkout', '', 'migrate');

void main() {
  test("the task's forge branch is offered first, named as this task's branch, and the forward is kept", () async {
    final o = await _open(forgeBranch: 'porelo/migrate');
    await o.settings.rememberForwardedBranch(o.owner.name, 'checkout', '', 'migrate', 'older');
    final log = <String>[];

    final said = await _approve(o, log);

    expect(log, <String>[
      'branches of migrate',
      'ask migrate among main,porelo/migrate, first "porelo/migrate" (this task\'s branch)',
    ]);
    expect(o.backend.approvals.single, (name: 'migrate', branch: 'porelo/migrate', repository: null));
    expect(said, contains('was forwarded to porelo/migrate'));
    expect(_kept(o), 'porelo/migrate');
  });

  test('without a forge branch the one last forwarded to is offered first, named as last used', () async {
    final o = await _open();
    await o.settings.rememberForwardedBranch(o.owner.name, 'checkout', '', 'migrate', 'fix-rounding');
    final log = <String>[];

    final said = await _approve(o, log, answer: 'fix-rounding');

    expect(log, <String>[
      'branches of migrate',
      'ask migrate among main,porelo/migrate, first "fix-rounding" (last used for this task)',
    ]);
    expect(o.backend.approvals.single.branch, 'fix-rounding');
    expect(said, contains('was forwarded to fix-rounding'));
  });

  test('with neither, nothing is offered first and no source is named', () async {
    final o = await _open();
    final log = <String>[];

    await _approve(o, log, answer: 'main');

    expect(log[1], 'ask migrate among main,porelo/migrate, first "" ()');
    expect(o.backend.approvals.single.branch, 'main');
    expect(_kept(o), 'main');
  });

  group('nothing is forwarded once another push is shown', () {
    // Harm: a push approved onto a branch other than the one chosen, or another push forwarded unseen.
    test('while the branches were read', () async {
      final o = await _open();
      final log = <String>[];

      final said = await _approve(o, log, whileReading: () => o.gate.looking = _another);

      expect(said, isNull);
      expect(log, <String>['branches of migrate'], reason: 'the branch is not even asked');
      expect(o.backend.approvals, isEmpty);
      expect(_kept(o), isNull);
    });

    test('while the branch was asked', () async {
      final o = await _open();
      final log = <String>[];

      final said = await _approve(o, log, whileAsking: () => o.gate.looking = _another);

      expect(said, isNull);
      expect(log, hasLength(2));
      expect(o.backend.approvals, isEmpty);
      expect(_kept(o), isNull);
    });
  });

  group('nothing is forwarded once another project is shown', () {
    final billing = Project.from(const <String, dynamic>{'name': 'billing', 'file': '/srv/billing/project.yml'});

    test('while the branches were read', () async {
      final o = await _open();
      final log = <String>[];

      final said = await _approve(o, log, whileReading: () => o.gate.project = billing);

      expect(said, isNull);
      expect(log, <String>['branches of migrate']);
      expect(o.backend.approvals, isEmpty);
    });

    test('while the branch was asked', () async {
      final o = await _open();
      final log = <String>[];

      final said = await _approve(o, log, whileAsking: () => o.gate.project = billing);

      expect(said, isNull);
      expect(log, hasLength(2));
      expect(o.backend.approvals, isEmpty);
    });
  });

  group('nothing is forwarded once the window no longer shows this gate', () {
    test('while the branches were read', () async {
      final o = await _open();
      final log = <String>[];
      var on = true;

      final said = await _approve(o, log, stillOn: () => on, whileReading: () => on = false);

      expect(said, isNull);
      expect(log, <String>['branches of migrate']);
      expect(o.backend.approvals, isEmpty);
    });

    test('while the branch was asked', () async {
      final o = await _open();
      final log = <String>[];
      var on = true;

      final said = await _approve(o, log, stillOn: () => on, whileAsking: () => on = false);

      expect(said, isNull);
      expect(log, hasLength(2));
      expect(o.backend.approvals, isEmpty);
      expect(_kept(o), isNull);
    });
  });

  test('a question put away forwards nothing and keeps nothing', () async {
    final o = await _open();
    final log = <String>[];

    final said = await _approve(o, log, answer: null);

    expect(said, isNull);
    expect(log, hasLength(2));
    expect(o.backend.approvals, isEmpty);
    expect(_kept(o), isNull);
  });

  // Harm: a branch kept as forwarded to that the daemon never forwarded to, offered first next time.
  test('a forward refused keeps no branch, and its words are answered', () async {
    final o = await _open();
    o.backend.refuseTheGate = const VarlinkException('org.fuin.porelo.Tasks1.MovedSinceReview', <String, dynamic>{});
    final log = <String>[];

    final said = await _approve(o, log);

    expect(log, hasLength(2));
    expect(o.backend.approvals, isEmpty);
    expect(said, contains('Nothing was forwarded.'));
    expect(_kept(o), isNull);
  });

  test('a branch that cannot be kept is said, and the forward is still answered', () async {
    final o = await _open();
    o.store.failing = true;
    final log = <String>[];

    final said = await _approve(o, log);

    expect(o.backend.approvals.single.branch, 'porelo/migrate');
    expect(log, hasLength(3));
    expect(log.last, startsWith('say The branch could not be kept for the next forward: '));
    expect(log.last, contains('No space left on device'));
    expect(said, contains('was forwarded to porelo/migrate'));
  });

  test('remembering a forward keeps the branch for that push of that project on that machine', () async {
    final o = await _open();
    final log = <String>[];

    await o.approval.rememberForward(
      o.owner.name,
      'checkout',
      o.gate.looking!,
      'release',
      say: (words) => log.add(words),
    );

    expect(log, isEmpty);
    expect(_kept(o), 'release');
  });

  group('keeping a key for a refused forward', () {
    const address = 'git@github.com:acme/checkout.git';
    const key = SshKey(path: '/home/person/.ssh/id_ed25519', type: 'ssh-ed25519', privateHalf: true, usable: true);

    /// The forward of [o] onto `porelo/migrate`, refused for its key.
    Future<void> refused(_Open o) async {
      o.backend
        ..refuseTheKeyFor = address
        ..theKeyRefusal = const <String, dynamic>{
          'outcome': 'NO_CREDENTIAL',
          'address': address,
          'source': '',
          'id': '',
          'fingerprint': '',
          'forge': 'UNKNOWN',
          'command': <String>['porelo', 'credentials', 'keys'],
          'message': 'No key is declared for the address.',
        };
      await _approve(o, <String>[]);
      expect(o.gate.keyRefused?.branch, 'porelo/migrate');
      expect(o.backend.approvals, isEmpty);
    }

    test(
      'the key is kept, the push forwarded onto the refused branch, that branch kept, and its words answered',
      () async {
        final o = await _open();
        await refused(o);
        final said = <String>[];

        final answer = await o.approval.keepKey(o.owner, fleet: o.fleet, key: key, say: said.add);

        // As the machine mapped the refused address: a push-only exception on the instance, pointing at the key.
        final declared = o.backend.declared.single;
        expect(declared.instance, const CredentialInstance(adapter: 'git', address: 'https://github.com/'));
        expect(declared.kind, 'ssh-key');
        expect(declared.exception?.service, 'git');
        expect(declared.exception?.functions, <String>['push']);
        expect((declared.source, declared.location), ('FILE', '/home/person/.ssh/id_ed25519'));
        expect(o.backend.checkedNeeds.single.address, address);
        expect(o.backend.checkedNeeds.single.function, 'push');
        expect(o.backend.approvals.single.branch, 'porelo/migrate');
        expect(_kept(o), 'porelo/migrate');
        expect(answer, contains('was forwarded to porelo/migrate'));
        expect(said, isEmpty);
      },
    );

    // Harm: a key of the agent is kept by a path that is none, so the machine cannot find it again.
    test('a key from the ssh agent is kept by its fingerprint', () async {
      final o = await _open();
      await refused(o);
      const agentKey = SshKey(
        path: '',
        type: 'ssh-ed25519',
        fingerprint: 'SHA256:agentKeyOfThePerson',
        usable: true,
        found: 'AGENT',
      );

      await o.approval.keepKey(o.owner, fleet: o.fleet, key: agentKey, say: (_) {});

      final declared = o.backend.declared.single;
      expect((declared.source, declared.location), ('AGENT', 'SHA256:agentKeyOfThePerson'));
      expect(declared.exception?.functions, <String>['push']);
    });

    // Harm: a key the machine refused, or answered for without an outcome, is taken as kept and the push forwarded.
    for (final answer in [
      const CredentialDeclared(
        record: CredentialRecord(id: 'push-key'),
        outcome: 'KIND_REFUSED',
        detail: 'not here',
      ),
      const CredentialDeclared(record: CredentialRecord(id: 'push-key'), recorded: true),
      const CredentialDeclared(
        record: CredentialRecord(id: 'push-key'),
        outcome: 'READY',
      ),
    ]) {
      test('a declaration answered ${answer.outcome.isEmpty ? 'without an outcome' : answer.outcome}'
          '${answer.recorded ? '' : ', not recorded,'} keeps nothing and forwards nothing', () async {
        final o = await _open();
        await refused(o);
        o.backend.nextDeclare = answer;

        final said = await o.approval.keepKey(o.owner, fleet: o.fleet, key: key, say: (_) {});

        expect(o.backend.approvals, isEmpty);
        expect(said, answer.detail.isEmpty ? contains('did not keep the key') : contains('not here'));
      });
    }

    // Harm: a key is kept at an instance nobody named, because the machine could not map the address.
    test('where the machine names no instance for the address, nothing is kept', () async {
      final o = await _open();
      await refused(o);
      o.backend.nextCheck = const CredentialChecked(outcome: 'INSTANCE_UNKNOWN', detail: 'no adapter covers it');

      final answer = await o.approval.keepKey(o.owner, fleet: o.fleet, key: key, say: (_) {});

      expect(o.backend.declared, isEmpty);
      expect(o.backend.approvals, isEmpty);
      expect(answer, contains('no adapter covers it'));
    });

    // Harm: a branch kept as forwarded to that the daemon never forwarded to, offered first next time.
    test('a forward refused again keeps no branch, and its words are answered', () async {
      final o = await _open();
      await refused(o);
      o.backend.refuseTheGate = const VarlinkException('org.fuin.porelo.Tasks1.MovedSinceReview', <String, dynamic>{});

      final answer = await o.approval.keepKey(o.owner, fleet: o.fleet, key: key, say: (_) {});

      expect(o.backend.declared, hasLength(1));
      expect(o.backend.approvals, isEmpty);
      expect(_kept(o), isNull);
      expect(answer, contains('Nothing was forwarded.'));
    });

    test('without a refused forward nothing is kept or forwarded, and nothing is answered', () async {
      final o = await _open();

      final answer = await o.approval.keepKey(o.owner, fleet: o.fleet, key: key, say: (_) {});

      expect(answer, isEmpty);
      expect(o.backend.declared, isEmpty);
      expect(o.backend.approvals, isEmpty);
      expect(_kept(o), isNull);
    });

    test('a branch that cannot be kept is said, and the forward is still answered', () async {
      final o = await _open();
      await refused(o);
      o.store.failing = true;
      final said = <String>[];

      final answer = await o.approval.keepKey(o.owner, fleet: o.fleet, key: key, say: said.add);

      expect(said.single, startsWith('The branch could not be kept for the next forward: '));
      expect(answer, contains('was forwarded to porelo/migrate'));
    });
  });

  group('dropping the push', () {
    /// Drops the push of [o] on [machine], recording in [log] the question, the gate opened, and how often the
    /// machine's projects were listed at that moment; [why] is the person's answer and [stillThere] the window.
    Future<void> drop(
      _Open o,
      List<String> log, {
      Machine? machine,
      String? why = 'Wrong approach',
      bool Function()? stillThere,
    }) => o.approval.reject(
      machine ?? o.owner,
      fleet: o.fleet,
      askWhy: () async {
        log.add('ask why');
        return why;
      },
      stillThere: stillThere ?? () => true,
      openGate: () => log.add('open gate, listed ${o.backend.projectsListed}'),
    );

    test('a question put away drops nothing, opens nothing and reads nothing', () async {
      final o = await _open();
      final listed = o.backend.projectsListed;
      final log = <String>[];

      await drop(o, log, why: null);
      await pumpEventQueue();

      expect(log, <String>['ask why']);
      expect(o.backend.rejections, isEmpty);
      expect(o.backend.projectsListed, listed);
    });

    // Harm: a push dropped after the person left.
    test('nothing is dropped once the window went while it asked', () async {
      final o = await _open();
      final listed = o.backend.projectsListed;
      final log = <String>[];
      var there = true;

      await o.approval.reject(
        o.owner,
        fleet: o.fleet,
        askWhy: () async {
          log.add('ask why');
          there = false;
          return 'Wrong approach';
        },
        stillThere: () => there,
        openGate: () => log.add('open gate'),
      );
      await pumpEventQueue();

      expect(log, <String>['ask why']);
      expect(o.backend.rejections, isEmpty);
      expect(o.backend.projectsListed, listed);
    });

    test('nothing is dropped for a machine no longer listed', () async {
      final o = await _open();
      final log = <String>[];

      await drop(
        o,
        log,
        machine: const Machine(name: 'gone', socketPath: '/tmp/gone.sock'),
      );
      await pumpEventQueue();

      expect(log, <String>['ask why']);
      expect(o.backend.rejections, isEmpty);
    });

    test('a push dropped is said on the machine, the gate opened again, and then the machine read', () async {
      final o = await _open();
      final listed = o.backend.projectsListed;
      final subject = o.gate.looking!.subject;
      final log = <String>[];

      await drop(o, log);
      await pumpEventQueue();

      expect(o.backend.rejections, <String>['migrate']);
      expect(o.backend.rejectionReasons, <String>['Wrong approach']);
      expect(o.fleet.status, startsWith('$subject was dropped. The work is still in the mirror.'));
      expect(log, <String>['ask why', 'open gate, listed $listed']);
      expect(o.backend.projectsListed, listed + 1);
    });

    test('a drop that is refused is said, the gate stays as it is, and the machine is read', () async {
      final o = await _open(machine: _RefusesTheDrop.new);
      final listed = o.backend.projectsListed;
      final log = <String>[];

      await drop(o, log);
      await pumpEventQueue();

      expect(o.fleet.status, o.gate.problem);
      expect(o.gate.otherProblem, isNotNull);
      expect(log, <String>['ask why']);
      expect(o.backend.projectsListed, listed + 1);
    });
  });
}
