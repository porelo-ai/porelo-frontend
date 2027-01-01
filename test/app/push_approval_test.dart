import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/gate.dart' as contract;
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/gate.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/push_approval.dart';
import 'package:porelo_frontend/src/app/push_approval_acts.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/support/world.dart';
import '../support/going_to.dart';
import '../support/said.dart' as answers;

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
/// carries [forgeBranch] where one is given, and [machine] makes the machine from its tasks where given. Its owner is
/// [added] where given, listed beside this computer, so it can be forgotten.
Future<_Open> _open({String? forgeBranch, FakeBackend Function(List<Task> tasks)? machine, Machine? added}) async {
  final backend = (machine ?? FakeBackend.new)(<Task>[
    for (final task in World.work)
      if (forgeBranch != null && task.task == 'migrate')
        Task.from(answers.said(contract.Task.fromJson, <String, dynamic>{...wire(task), 'forgeBranch': forgeBranch}))
      else
        task,
  ])..nodeId = 'here';
  final store = _FailingStore();
  final settings = Settings(store);
  await settings.load();
  final machines = Machines(settings, reach: (_) => backend, tunnels: FakeTunnels());
  if (added != null) await machines.add(added);
  final owner = added ?? machines.current;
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
    required String reviewed,
    String? repository,
    String? reason,
  }) async => throw const DaemonRefusal('NoSuchPush', <String, dynamic>{});
}

/// A machine that answers an approval only once [answering] is completed.
class _AnswersLate extends FakeBackend {
  _AnswersLate(super.tasks);

  final answering = Completer<void>();

  @override
  Future<ForwardedPush> approve(
    String projectFile,
    String name,
    String? branch, {
    String? repository,
    String? commit,
  }) async {
    await answering.future;
    return super.approve(projectFile, name, branch, repository: repository, commit: commit);
  }
}

/// What the forge lists for the push's repository.
const OfferedBranches _offered = (branches: <String>['main', 'porelo/migrate'], defaultBranch: 'main');

/// Another push than the one shown, as a second waiting ref of the same gate.
final _another = PendingPush.from(
  answers.said(contract.PendingPush.fromJson, const <String, dynamic>{
    'name': 'shell',
    'commit': '0b1c2d3e4f5a6b7c8d9e0f1a2b3c4d5e6f7a8b9c',
    'subject': 'Another push',
    'waiting': '1 minute',
    'at': '2026-09-07T14:20:00Z',
  }),
);

/// Answers the forward of [o] with each step recorded in [log]: the branches read, the question with what it
/// offered first, and every word said. [whileReading] and [whileAsking] run inside those waits; [answer] is the
/// branch the person names.
Future<String?> _approve(
  _Open o,
  List<String> log, {
  String? answer = 'porelo/migrate',
  FutureOr<void> Function()? whileReading,
  FutureOr<void> Function()? whileAsking,
  bool Function()? stillOn,
}) => o.approval.approve(
  o.owner,
  fleet: o.fleet,
  stillOn: stillOn ?? () => true,
  branchesFor: (push) async {
    log.add('branches of ${push.name}');
    await whileReading?.call();
    return _offered;
  },
  askWhichBranch: (push, offered, first) async {
    log.add('ask ${push.name} among ${offered?.branches.join(',')}, first "${first.branch}" (${first.source})');
    await whileAsking?.call();
    return answer;
  },
  say: (words) => log.add('say $words'),
);

/// What [PushApprovalActs] offers the person for the push shown in [o]; the person then leaves the question.
Future<OfferedBranches?> _asked(_Open o) async {
  OfferedBranches? said;
  final shell = ShellModel();
  addTearDown(shell.dispose);
  await PushApprovalActs(
    approval: () => o.approval,
    machines: () => o.machines,
    gate: () => o.gate,
    shell: () => shell,
    notWatchedYet: (_) => fail('the machine is watched'),
    say: (words, {on}) {},
    placeOwner: () => null,
    askWhichBranch: (push, offered, first) async {
      said = offered;
      return null;
    },
    askWhy: () async => null,
    open: () => true,
  ).approve();
  return said;
}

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

  group('the branches offered', () {
    const web = 'git@forge.example.org:acme/web.git';
    // The push waits in the second repository, not in the project's own.
    FakeBackend ofTwo(List<Task> tasks) {
      final machine = FakeBackend(tasks);
      final project = Project.from(
        answers.said(contract.Project.fromJson, const <String, dynamic>{
          'name': 'checkout',
          'file': '/srv/checkout/project.yml',
          'repositories': <Map<String, dynamic>>[
            {'name': 'app', 'own': true, 'upstream': 'https://github.com/acme/app.git'},
            {'name': 'web', 'own': false, 'upstream': web},
          ],
        }),
      );
      final waiting = machine.theGate;
      return machine
        ..theProjectsItHas = <Project>[project]
        ..theGatesIn['app'] = GateState.from(
          answers.said(contract.PendingAnswer.fromJson, const <String, dynamic>{'pending': <Object>[]}),
        )
        ..theGatesIn['web'] = waiting;
    }

    // Harm: a push is forwarded onto a branch of another repository, or onto a "new" branch that is there already.
    test("are all those of the push's own repository, read on its machine, whatever its forge", () async {
      final o = await _open(machine: ofTwo);
      o.backend.sources
        ..rows = 2
        ..branches = {
          web: ['trunk', 'one', 'two', 'three', 'four'],
          'https://github.com/acme/app.git': ['wrong'],
        }
        ..defaults = {web: 'trunk'};
      final asked = await _asked(o);
      expect(asked?.branches, ['trunk', 'one', 'two', 'three', 'four']);
      expect(asked?.defaultBranch, 'trunk');
    });

    // Harm: a part of the list shown as all of it lets a branch that is there be taken for a new one.
    test('are none where the machine does not answer, or answers only a part', () async {
      for (final method in ['RepositoryBranches', 'RepositoryBranchesPage']) {
        final o = await _open(machine: ofTwo);
        o.backend.sources
          ..rows = 1
          ..branches = {
            web: ['trunk', 'one'],
          }
          ..failing[method] = const DaemonRefusal('UpstreamUnreadable', <String, dynamic>{});
        expect(await _asked(o), isNull, reason: method);
        expect(o.backend.sources.asked.last, startsWith(method));
      }
    });
  });

  group('work that goes back into a checkout', () {
    const target = WorkTarget(kind: WorkTarget.checkout, address: '/home/me/shop', branch: 'porelo/migrate');

    Future<_Open> into() => _open(machine: (tasks) => FakeBackend(tasks)..theTargets['checkout'] = target);

    // Harm: a branch asked or sent takes the work to a branch of a forge nobody meant, or puts it over the person's own.
    test('is approved without a branch, asks no forge, and says where it is', () async {
      final o = await into();
      final log = <String>[];
      final said = await _approve(o, log, answer: '');
      expect(log, <String>['ask migrate among null, first "" ()']);
      expect(o.backend.approvals.single.branch, isNull);
      expect(said, allOf(contains('/home/me/shop'), contains('porelo/migrate'), contains(o.owner.name)));
      expect(said, isNot(contains('forwarded')));
      expect(_kept(o), isNull);
    });

    test('is not approved where the person leaves the question', () async {
      final o = await into();
      expect(await _approve(o, <String>[], answer: null), isNull);
      expect(o.backend.approvalsAsked, isEmpty);
    });

    // Harm: a good approval is said as not done, and offered again, since no subtree's repository got anything.
    test('of a task on several directories is done once the checkout has it', () async {
      final o = await into();
      o.backend.sayOfTask('porelo-checkout-migrate', const <String, dynamic>{
        'sources': <dynamic>[
          <String, dynamic>{'directory': 'lib', 'address': 'https://forge.example.org/lib', 'branch': 'porelo/migrate'},
        ],
      });
      await pumpEventQueue();
      final said = await _approve(o, <String>[], answer: '');
      expect(said, contains('is in the checkout /home/me/shop'));
      expect(o.gate.sourcesHeld, isNull);
      expect(o.gate.looking, isNull);
    });

    // Harm: with the branch checked out or taken there is no way on, or the person's own work is written over.
    for (final (name, parameters, suggested) in const <(String, Map<String, dynamic>, String)>[
      ('BranchCheckedOut', <String, dynamic>{'branch': 'porelo/migrate', 'checkout': '/home/me/shop'}, ''),
      ('BranchExists', <String, dynamic>{'branch': 'porelo/migrate', 'at': 'abcdef0'}, 'porelo/migrate-2'),
    ]) {
      test('goes onto a branch the person names after $name', () async {
        final o = await into();
        o.backend.refuseTheGate = DaemonRefusal(name, parameters);
        expect(await _approve(o, <String>[], answer: ''), contains('porelo/migrate'));
        expect(o.gate.refusedInTheCheckout, (branch: 'porelo/migrate', suggested: suggested));
        o.backend.refuseTheGate = null;
        final log = <String>[];
        final said = await _approve(o, log, answer: 'mine');
        expect(log.single, contains('first "$suggested"'));
        expect(o.backend.approvals.single.branch, 'mine');
        expect(said, startsWith('mine is in the checkout /home/me/shop'));
        expect(o.gate.refusedInTheCheckout, isNull);
      });
    }
  });

  // Harm: the same push on another machine is said to have been refused, and another branch is asked for it there.
  test('a branch refused in one checkout is not said of the same push elsewhere', () async {
    const target = WorkTarget(kind: WorkTarget.checkout, address: '/home/me/shop', branch: 'porelo/migrate');
    FakeBackend machine(List<Task> tasks) => FakeBackend(tasks)..theTargets['checkout'] = target;
    final o = await _open(machine: machine);
    o.backend.refuseTheGate = const DaemonRefusal('BranchCheckedOut', <String, dynamic>{'branch': 'porelo/migrate'});
    await _approve(o, <String>[], answer: '');
    final push = o.gate.looking!;
    expect(o.gate.refusedInTheCheckout, isNotNull);
    final other = machine(World.work);
    await o.gate.lookAt(other, other.theProjectsItHas.firstWhere((project) => project.name == 'checkout'));
    await o.gate.look(other, o.gate.waiting.single);
    expect((o.gate.looking!.id, o.gate.looking!.commit), (push.id, push.commit));
    expect(o.gate.refusedInTheCheckout, isNull);
  });

  // Harm: the person is offered another name for work that is behind what the branch holds.
  test('a branch that moved at the forge is said with what to do, and no other name', () async {
    final o = await _open();
    o.backend.refuseTheGate = DaemonRefusal('BranchMoved', <String, dynamic>{'branch': 'feature', 'now': 'b' * 40});
    final said = await _approve(o, <String>[]);
    expect(said, allOf(contains('feature'), contains('up to date'), isNot(contains('-2'))));
    expect(o.gate.refusedInTheCheckout, isNull);
  });

  // Harm: the branches of the address the entry has now are offered for a push that goes elsewhere.
  test('the branches offered are those of the address the push goes to', () async {
    const kept = 'https://forge.example.org/acme/kept.git';
    final o = await _open(
      machine: (tasks) =>
          FakeBackend(tasks)..theTargets['checkout'] = const WorkTarget(kind: WorkTarget.forge, address: kept),
    );
    o.backend.sources.branches = {
      kept: ['trunk'],
    };
    expect((await _asked(o))?.branches, ['trunk']);
  });

  // Harm: the target is lost as the push is told apart by its repository, and the window asks for a forge's branch.
  test('a push keeps its target in its repository', () {
    const target = WorkTarget(kind: WorkTarget.checkout, address: '/home/me/shop');
    expect(_another.goingTo(target).inRepository('shop').target, target);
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
    final billing = Project.from(
      answers.said(contract.Project.fromJson, const <String, dynamic>{
        'name': 'billing',
        'file': '/srv/billing/project.yml',
      }),
    );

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

  group('nothing is forwarded once the machine is no longer listed', () {
    const orchard = Machine(name: 'orchard', socketPath: '/tmp/orchard.sock');

    // Harm: a push goes out from a machine the person took off the list while the window waited.
    test('while the branches were read', () async {
      final o = await _open(added: orchard);
      final log = <String>[];

      final said = await _approve(o, log, whileReading: () => o.machines.forget(o.owner));

      expect(o.machines.all, isNot(contains(orchard)));
      expect(said, isNull);
      expect(log, <String>['branches of migrate'], reason: 'the branch is not even asked');
      expect(o.backend.approvalsAsked, isEmpty);
    });

    test('while the branch was asked', () async {
      final o = await _open(added: orchard);
      final log = <String>[];

      final said = await _approve(o, log, whileAsking: () => o.machines.forget(o.owner));

      expect(o.machines.all, isNot(contains(orchard)));
      expect(said, isNull);
      expect(log, hasLength(2));
      expect(o.backend.approvalsAsked, isEmpty);
      expect(_kept(o), isNull);
    });
  });

  // Harm: a branch is asked for, or something forwarded, where the gate shows nothing to judge.
  group('nothing is read, asked or forwarded', () {
    test('where the gate shows no push', () async {
      final o = await _open();
      o.gate.looking = null;
      final log = <String>[];

      expect(await _approve(o, log), isNull);
      expect(log, isEmpty);
      expect(o.backend.approvalsAsked, isEmpty);
    });

    test('where the gate shows no project', () async {
      final o = await _open();
      o.gate.project = null;
      final log = <String>[];

      expect(await _approve(o, log), isNull);
      expect(log, isEmpty);
      expect(o.backend.approvalsAsked, isEmpty);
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
    o.backend.refuseTheGate = const DaemonRefusal('MovedSinceReview', <String, dynamic>{});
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

  group('a task on several repositories', () {
    const sources = <dynamic>[
      <String, dynamic>{
        'directory': 'libs/core',
        'address': 'https://forge.example.org/core',
        'branch': 'porelo/migrate',
      },
      <String, dynamic>{
        'directory': 'apps/web',
        'address': 'https://forge.example.org/web',
        'branch': 'porelo/migrate',
      },
    ];

    const toEach = WorkTarget(kind: WorkTarget.sources, address: '');

    test('whose work goes to each of them is approved without a branch asked, sent or kept', () async {
      final o = await _open(machine: (tasks) => FakeBackend(tasks)..theTargets['checkout'] = toEach);
      o.backend.sayOfTask('porelo-checkout-migrate', const <String, dynamic>{
        'sources': sources,
        'checkoutMade': <String, dynamic>{'path': '/srv/all', 'project': 'checkout', 'repository': 'all'},
      });
      await pumpEventQueue();
      final log = <String>[];

      final said = await _approve(o, log);

      expect(log, isEmpty);
      expect(o.backend.approvals.single.branch, isNull);
      expect(said, contains('apps/web: pushed to porelo/migrate'));
      expect(_kept(o), isNull);
    });

    // Harm: the branch of a forward that did not go everywhere is offered next time as one that worked.
    test('keeps the branch only once every repository has the work', () async {
      final o = await _open();
      o.backend.sayOfTask('porelo-checkout-migrate', const <String, dynamic>{'sources': sources});
      await pumpEventQueue();
      o.backend.releasesNext['apps/web'] = (state: 'refused', detail: 'no write access');

      await _approve(o, <String>[]);
      expect(_kept(o), isNull);
      expect(o.backend.approvals, isEmpty);

      await o.approval.approveAgain(o.owner, fleet: o.fleet, say: (_) {});
      expect(_kept(o), 'porelo/migrate');
      expect(o.backend.approvalsAsked.map((each) => each.branch), <String>['porelo/migrate', 'porelo/migrate']);
    });

    const made = <String, dynamic>{'path': '/srv/all', 'project': 'checkout', 'repository': 'all'};

    /// The gate's push with a second container of the same work, of which the machine says [more] instead.
    Future<_Open> withAnother(
      Map<String, dynamic> more, {
      Map<String, dynamic> of = const <String, dynamic>{},
      WorkTarget target = toEach,
    }) => _open(
      machine: (tasks) => FakeBackend(<Task>[
        for (final task in tasks)
          if (task.task == 'migrate') ...<Task>[
            Task.from(
              answers.said(contract.Task.fromJson, <String, dynamic>{
                ...wire(task),
                'name': 'porelo-checkout-migrate-2',
                ...more,
              }),
            ),
            Task.from(answers.said(contract.Task.fromJson, <String, dynamic>{...wire(task), ...of})),
          ] else
            task,
      ])..theTargets['checkout'] = target,
    );

    // Harm: the repositories of an earlier container of that name are taken for those of this push.
    for (final (what, more, of) in <(String, Map<String, dynamic>, Map<String, dynamic>)>[
      ('only one was made by Porelo', {'sources': sources, 'checkoutMade': made}, {}),
      (
        'they name other repositories',
        {'sources': sources, 'checkoutMade': made},
        {
          'sources': <dynamic>[sources.first],
          'checkoutMade': made,
        },
      ),
      ('only one is on several repositories', {'sources': sources}, {}),
    ]) {
      test('of two containers of one name asks the branch and takes no directories where $what', () async {
        final o = await withAnother(
          more,
          of: of,
          target: const WorkTarget(kind: WorkTarget.forge, address: 'https://f.example/x'),
        );
        final log = <String>[];

        final said = await _approve(o, log);

        expect(log, contains(startsWith('ask migrate')));
        expect(o.backend.approvals.single.branch, 'porelo/migrate');
        expect(said, contains('was forwarded to porelo/migrate'));
      });
    }

    test('of two containers that agree asks no branch for a checkout Porelo made', () async {
      const both = <String, dynamic>{'sources': sources, 'checkoutMade': made};
      final o = await withAnother(both, of: both);
      final log = <String>[];
      await _approve(o, log);
      expect(log, isEmpty);
      expect(o.backend.approvalsAsked.single.branch, isNull);
    });

    // Harm: the review closes under an approval still on its way, and with it what that one comes back with.
    test('a second press while the first is on its way leaves the review open and is said', () async {
      late _AnswersLate late;
      final o = await _open(machine: (tasks) => late = _AnswersLate(tasks)..theTargets['checkout'] = toEach);
      o.backend
        ..sayOfTask('porelo-checkout-migrate', const <String, dynamic>{'sources': sources, 'checkoutMade': made})
        ..releasesNext['apps/web'] = (state: 'refused', detail: 'no write access');
      await pumpEventQueue();
      final said = <String>[];
      final shell = ShellModel();
      addTearDown(shell.dispose);
      var moves = 0;
      shell.addListener(() => moves++);
      final acts = PushApprovalActs(
        approval: () => o.approval,
        machines: () => o.machines,
        gate: () => o.gate,
        shell: () => shell,
        notWatchedYet: (_) {},
        say: (words, {on}) => said.add(words),
        placeOwner: () => null,
        askWhichBranch: (push, offered, first) async => null,
        askWhy: () async => null,
        open: () => true,
      );

      final first = acts.approve();
      await acts.approve().timeout(const Duration(seconds: 5), onTimeout: () {});

      expect(said.single, contains('on its way'));
      expect(moves, 0);
      late.answering.complete();
      await first;
      expect(said.last, contains('Not every repository got'));
      expect(moves, 0);
    });

    test('is no forward where the machine does not say what each got', () async {
      final o = await _open();
      o.backend
        ..sayOfTask('porelo-checkout-migrate', const <String, dynamic>{'sources': sources})
        ..saysNoSources = true;
      await pumpEventQueue();

      final said = await _approve(o, <String>[]);

      expect(said, contains('does not say what each repository got'));
      expect(_kept(o), isNull);
    });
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
      o.backend.refuseTheGate = const DaemonRefusal('MovedSinceReview', <String, dynamic>{});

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
