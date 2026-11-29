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
/// carries [forgeBranch] where one is given.
Future<_Open> _open({String? forgeBranch}) async {
  final backend = FakeBackend(<Task>[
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
}
