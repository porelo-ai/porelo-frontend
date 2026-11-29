import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/operations.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/window_task_starts.dart';
import 'package:porelo_planning/planning_fake.dart' show MockPlanningSource;
import 'package:porelo_planning/porelo_planning.dart';

import '../support/planned_orders.dart';

void main() {
  const laptop = Machine(name: 'laptop', socketPath: '/run/laptop.sock');
  const builder = Machine(name: 'builder', socketPath: '/run/builder.sock');
  const host = Machine(name: 'host', socketPath: '/run/host.sock', kind: 'host');

  group('where a planned task runs', () {
    // Harm: a story's task starts on a machine that does not carry its project while one that does is watched.
    test('a host that carries the project comes before any other machine', () {
      final carrying = {builder, host, laptop};
      expect(plannedTaskMachine([laptop, builder, host], laptop, carrying.contains), host);
    });

    // Harm: as above, where no host carries it.
    test('without a host, the machine that carries it, the one connected first', () {
      expect(plannedTaskMachine([laptop, builder, host], laptop, {builder}.contains), builder);
      expect(plannedTaskMachine([builder, laptop], laptop, {builder, laptop}.contains), laptop);
    });

    // Harm: a project no watched machine carries is never started, or started somewhere at random.
    test('where none carries it, the machine the window is connected to', () {
      expect(plannedTaskMachine([laptop, builder, host], builder, (_) => false), builder);
      expect(plannedTaskMachine(const [], null, (_) => true), isNull);
    });
  });

  group('the window starts a planned task', () {
    late MemorySettingsStore store;
    late Settings settings;
    late _Starting machine;

    setUp(() async {
      store = MemorySettingsStore();
      settings = Settings(store);
      await settings.load();
      machine = _Starting();
    });

    WindowTaskStarts starts({Machine? on = laptop}) =>
        WindowTaskStarts(machineFor: (_) => on, backendOf: (_) => machine, settings: settings, providerOf: (_) => 'p');

    // Harm: a task starts with arguments the planner did not order, or the screen keeps names Start did not give.
    test('Start gets the order as given, and the task and container Porelo answered come back', () async {
      final order = (await plannedOrders()).first;
      final hook = starts();

      final started = await hook(MockPlanningSource('planner'), 'demo', 'ST291', order);

      expect(machine.started.single, {
        'project': 'demo',
        'repository': order.repository,
        'agent': order.agent,
        'model': order.model,
        'mode': order.mode,
        'prompt': order.prompt,
        'rights': order.rights,
        'projectServices': order.projectServices,
      });
      expect(order.rights, isNotEmpty, reason: 'the order of a building role names its rights');
      expect(started.container, 'porelo-demo-${order.repository}');
      expect(started.task, order.repository, reason: 'the name the machine lists for that container');
      expect(hook.startedOn('demo', started.container), laptop);
    });

    // Harm: a planned stage starts writable with a gate, without the issues as the planner holds them, or without the
    // result file it is to hand back; or its result file is not kept, so its result never reaches the planner.
    test('a stage starts read only with its result file and given issues, and keeps its result file', () async {
      final order = PlanningTaskOrder.from(
        workOrder(stageRole, {
          'offer': '00000000-0000-4000-8000-0000000005a1',
          'repository': 'porelo',
          'issues': ['PI68'],
          'agent': 'claude',
          'model': 'opus',
          'mode': 'AGENT',
          'prompt': 'Analyse PI68 and write analysis.json.',
          'result': 'analysis.json',
          'given': [
            {'name': 'PI68.md', 'text': '# PI68\n'},
          ],
        }),
      );

      final started = await starts()(MockPlanningSource('planner'), 'demo', 'ST366', order);

      expect(machine.started.single, {
        'project': 'demo',
        'repository': 'porelo',
        'agent': 'claude',
        'model': 'opus',
        'mode': 'AGENT',
        'prompt': 'Analyse PI68 and write analysis.json.',
        'result': 'analysis.json',
        'readOnly': true,
        'given': {'PI68.md': '# PI68\n'},
        'rights': ['report'],
        'projectServices': true,
      });
      expect(settings.plannedOffer('laptop', started.container)!.result, 'analysis.json');
    });

    // Harm: a task of a project kept in a tracker starts without knowing which issue and phase it works on.
    test('a task that works a tracker issue starts with the issue and phase its order names', () async {
      final order = PlanningTaskOrder.from(
        workOrder(authorRole, {
          'offer': '00000000-0000-4000-8000-0000000006a1',
          'repository': 'porelo-frontend',
          'issues': ['porelo-frontend#617'],
          'agent': 'claude',
          'model': 'opus',
          'mode': 'AGENT',
          'prompt': 'Build porelo-frontend#617.',
          'work': {'issue': 'porelo-ai/porelo-frontend#617', 'phase': 'Implementing'},
        }),
      );

      await starts()(MockPlanningSource('planner'), 'demo', 'porelo-project#370', order);

      expect(machine.started.single['work'], (issue: 'porelo-ai/porelo-frontend#617', phase: 'Implementing'));
    });

    // Harm: a task reading another task's work starts at another place than the planner read, or holding the right
    // to push or the project's services.
    test('a run starts with the rights and the place its order names, as the planner read them', () async {
      final order = PlanningTaskOrder.from(
        workOrder(reviewerRole, {
          'offer': '00000000-0000-4000-8000-0000000006a2',
          'repository': 'porelo',
          'issues': ['porelo#617'],
          'agent': 'claude',
          'model': 'opus',
          'mode': 'AGENT',
          'prompt': 'Review the push of porelo#617.',
          'place': {
            'gatePush': {'name': 'porelo-617', 'repository': 'porelo'},
          },
        }),
      );

      await starts()(MockPlanningSource('planner'), 'demo', 'ST617', order);

      expect(machine.started.single['rights'], ['reply', 'openThreads']);
      expect(machine.started.single['projectServices'], isFalse);
      expect(machine.started.single.containsKey('readOnly'), isFalse, reason: 'no kind of workspace it did not name');
      expect(machine.started.single['task'], 'porelo-reviewer', reason: 'never the name of the push it reviews');
      expect(machine.started.single['place'], {
        'gatePush': {'name': 'porelo-617', 'repository': 'porelo'},
      });
    });

    // Harm: a start with Porelo's default set, own work with the right to push, where a narrower one was ordered.
    test('an order without rights starts nothing, and one naming none reaches Start as an empty list', () async {
      final watcher = plannedRole('watcher', 'REPORTS_FINDINGS', 'none', const [], projectServices: false);
      final members = <String, dynamic>{
        'offer': '00000000-0000-4000-8000-0000000006b1',
        'repository': 'porelo',
        'issues': ['porelo#617'],
        'agent': 'claude',
        'model': 'opus',
        'mode': 'UNATTENDED',
        'prompt': 'Watch porelo#617.',
      };
      expect(
        () => PlanningTaskOrder.from(workOrder(watcher, members)..remove('rights')),
        throwsFormatException,
        reason: 'the planning screen takes no order that leaves its rights to a default',
      );

      await starts()(
        MockPlanningSource('planner'),
        'demo',
        'ST617',
        PlanningTaskOrder.from(workOrder(watcher, members)),
      );

      expect(machine.started.single.containsKey('rights'), isTrue);
      expect(machine.started.single['rights'], isEmpty);
      expect(machine.started.single['noGate'], isTrue);
      expect(machine.started.single['projectServices'], isFalse);
    });

    // Harm: a role a project names in its own words is dropped, or decides something by how its name reads.
    test("a project's own role is started with its parts, and kept by its name and how it ends", () async {
      final tester = plannedRole(
        'READER tester (2nd)',
        'REPORTS_FINDINGS',
        'foreign',
        ['openThreads', 'report'],
        projectServices: false,
        writeAs: 'review',
      );
      final order = PlanningTaskOrder.from(
        workOrder(tester, {
          'offer': '00000000-0000-4000-8000-0000000006b2',
          'repository': 'porelo',
          'issues': ['porelo#617'],
          'agent': 'claude',
          'model': 'opus',
          'mode': 'UNATTENDED',
          'prompt': 'Test the push of porelo#617.',
          'place': {
            'gatePush': {'name': 'porelo-617'},
          },
        }),
      );

      final started = await starts()(MockPlanningSource('planner'), 'demo', 'ST617', order);

      expect(machine.started.single['rights'], ['openThreads', 'report']);
      final kept = settings.plannedOffer('laptop', started.container)!;
      expect((kept.role, kept.endKind), ('READER tester (2nd)', 'REPORTS_FINDINGS'));
      expect(kept.stage, 'Reading', reason: 'from how it ends, not from a word in its name');
    });

    // Harm: a role's name turns the text around it in an operation's title and in the window's log; or a task
    // reading another task's work is asked of Start as the repository's own task, and takes that task up.
    test('no order reaches a start with a turning role name, or at another task\'s work without a name of its own', () {
      final members = <String, dynamic>{
        'offer': '00000000-0000-4000-8000-0000000006b4',
        'repository': 'porelo',
        'issues': ['porelo#617'],
        'agent': 'claude',
        'model': 'opus',
        'mode': 'UNATTENDED',
        'prompt': 'Read the push of porelo#617.',
        'place': {
          'gatePush': {'name': 'porelo-617'},
        },
      };
      final turned = plannedRole('re${String.fromCharCode(0x202e)}viewer', 'GIVES_POINTS', 'foreign', [
        'reply',
      ], projectServices: false);
      // The planning screen reads every order before the window's start sees it, and the window relies on it.
      expect(() => PlanningTaskOrder.from(workOrder(turned, members)), throwsFormatException);
      expect(() => PlanningTaskOrder.from(workOrder(reviewerRole, members)..remove('ownTask')), throwsFormatException);
      expect(PlanningTaskOrder.from(workOrder(reviewerRole, members)).ownTask, isTrue);
    });

    // Harm: the person is told a discussion changes and pushes nothing, and one that may push is started under
    // those words.
    test(
      'a discussion ordered with the right to push, or not over every repository, is refused before any form',
      () async {
        // Not over every repository, or with no workspace, a discussion's order is refused by the planning screen.
        for (final members in <Map<String, dynamic>>[
          {'allRepositories': null},
          {'noGate': true},
        ]) {
          expect(
            () => PlanningTaskOrder.from(
              discussionOrderOf({
                'offer': '00000000-0000-4000-8000-0000000006b3',
                'issues': <String>[],
                'agent': 'codex',
                'model': 'mock-model',
                'mode': 'AGENT',
                'prompt': 'Discuss this idea.',
                ...members,
              })..removeWhere((_, value) => value == null),
            ),
            throwsFormatException,
            reason: '$members',
          );
        }
        // One with the right to push it takes, since a discussion has no role to hold its rights to.
        for (final members in <Map<String, dynamic>>[
          {
            'rights': ['push'],
          },
        ]) {
          final order = PlanningTaskOrder.from(
            discussionOrderOf({
              'offer': '00000000-0000-4000-8000-0000000006b3',
              'issues': <String>[],
              'agent': 'codex',
              'model': 'mock-model',
              'mode': 'AGENT',
              'prompt': 'Discuss this idea.',
              ...members,
            })..removeWhere((_, value) => value == null),
          );
          var asked = false;
          final hook = starts()
            ..chooseDiscussion = (_, _, _) async {
              asked = true;
              return null;
            };

          await expectLater(
            hook(MockPlanningSource('planner'), 'demo', '', order),
            throwsA(isA<PlanningRefusal>().having((refusal) => refusal.name, 'name', 'UnknownOrder')),
          );
          expect(asked, isFalse, reason: 'the form never opens');
          expect(machine.started, isEmpty);
          expect(machine.discussed, isEmpty);
        }
      },
    );

    // Harm: a reviewer takes up a stopped reviewer of an earlier round, with its older head and points, or one of another
    // project's name is counted as held; or a reviewer with no free name starts anyway.
    test('a reviewer starts under the first reviewer name no task of its project holds, stopped or not', () async {
      PlanningTaskOrder reviewer(String offer) => PlanningTaskOrder.from(
        workOrder(reviewerRole, {
          'offer': offer,
          'repository': 'porelo',
          'issues': ['porelo#617'],
          'agent': 'claude',
          'model': 'opus',
          'mode': 'AGENT',
          'prompt': 'Review the push of porelo#617.',
          'place': {
            'gatePush': {'name': 'porelo-617', 'repository': 'porelo'},
          },
        }),
      );
      machine
        ..list(Task.from({'name': 'porelo-demo-porelo-reviewer', 'task': 'porelo-reviewer', 'project': 'demo'}))
        ..list(Task.from({'name': 'porelo-other-porelo-reviewer-2', 'task': 'porelo-reviewer-2', 'project': 'other'}));

      await starts()(MockPlanningSource('planner'), 'demo', 'ST617', reviewer('00000000-0000-4000-8000-0000000006b1'));
      expect(machine.started.last['task'], 'porelo-reviewer-2');

      for (var n = 3; n <= 9; n++) {
        machine.list(
          Task.from({'name': 'porelo-demo-porelo-reviewer-$n', 'task': 'porelo-reviewer-$n', 'project': 'demo'}),
        );
      }
      final full = reviewer('00000000-0000-4000-8000-0000000006b2');
      await expectLater(
        starts()(MockPlanningSource('planner'), 'demo', 'ST617', full),
        throwsA(isA<PlanningRefusal>().having((refusal) => refusal.name, 'name', 'NoReviewerName')),
      );
      expect(machine.started, hasLength(1));
      expect(settings.planningOfferHanded(full.offer!), isFalse, reason: 'refused before its offer was handed');
    });

    // Harm: an issue's build its blocker held back lands on the repository's running author task, or takes up a stopped
    // task of an earlier build; or one with no free name starts anyway.
    test('a freed author build starts under the first name of its own no task of its project holds', () async {
      PlanningTaskOrder freed(String offer) => PlanningTaskOrder.from(
        workOrder(builderRole, {
          'offer': offer,
          'repository': 'porelo',
          'issues': ['porelo#618'],
          'agent': 'claude',
          'model': 'opus',
          'mode': 'UNATTENDED',
          'prompt': 'Build porelo#618.',
          // As the planner marks the building work of an issue its run's start held back.
          'ownTask': true,
        }),
      );
      machine
        ..list(Task.from({'name': 'porelo-demo-porelo', 'task': 'porelo', 'project': 'demo', 'running': true}))
        ..list(Task.from({'name': 'porelo-demo-porelo-2', 'task': 'porelo-2', 'project': 'demo'}));

      await starts()(MockPlanningSource('planner'), 'demo', 'ST618', freed('00000000-0000-4000-8000-0000000006d1'));
      expect(machine.started.last['task'], 'porelo-3', reason: 'never the running author, never a stopped build');
      expect(machine.started.last['rights'], ['push', 'reply'], reason: 'a name of its own changes no right');

      for (var n = 4; n <= 9; n++) {
        machine.list(Task.from({'name': 'porelo-demo-porelo-$n', 'task': 'porelo-$n', 'project': 'demo'}));
      }
      // An author sent back is no held-back build: it runs the task its order names again, here one that was
      // itself started under a name of its own, which the window could not tell from its place.
      await starts()(
        MockPlanningSource('planner'),
        'demo',
        'ST618',
        PlanningTaskOrder.from(
          workOrder(builderRole, {
            'offer': '00000000-0000-4000-8000-0000000006d3',
            'repository': 'porelo',
            'issues': ['porelo#618'],
            'agent': 'claude',
            'model': 'opus',
            'mode': 'UNATTENDED',
            'prompt': 'Rework porelo#618.',
            'place': {'ownPullRequest': true},
            'task': 'porelo-3',
          }),
        ),
      );
      expect(
        machine.started.last['task'],
        'porelo-3',
        reason: 'an author sent back runs the task its order names, never a new name and never the repository\'s',
      );
      machine.started.removeLast();

      final full = freed('00000000-0000-4000-8000-0000000006d2');
      await expectLater(
        starts()(MockPlanningSource('planner'), 'demo', 'ST618', full),
        throwsA(isA<PlanningRefusal>().having((refusal) => refusal.name, 'name', 'NoTaskName')),
      );
      expect(machine.started, hasLength(1));
      expect(settings.planningOfferHanded(full.offer!), isFalse, reason: 'refused before its offer was handed');
    });

    // Harm: a name Porelo refuses is handed to Start, the offer spent on it; or a machine whose tasks cannot be read
    // starts a reviewer under a name it may already hold.
    test(
      'a reviewer with no name Porelo takes, or on a machine not read, is refused before its offer is handed',
      () async {
        PlanningTaskOrder reviewer(String offer, String repository) => PlanningTaskOrder.from(
          workOrder(reviewerRole, {
            'offer': offer,
            'repository': repository,
            'issues': ['porelo#617'],
            'agent': 'claude',
            'model': 'opus',
            'mode': 'AGENT',
            'prompt': 'Review.',
          }),
        );
        // porelo-demo_<repository>-reviewer fits in 64 characters with this repository, its -2 to -9 do not.
        final long = 'r' * 43;
        machine.list(Task.from({'name': 'porelo-demo_$long-reviewer', 'task': '$long-reviewer', 'project': 'demo'}));
        final odd = reviewer('00000000-0000-4000-8000-0000000006c1', long);
        await expectLater(
          starts()(MockPlanningSource('planner'), 'demo', 'ST617', odd),
          throwsA(
            isA<PlanningRefusal>()
                .having((refusal) => refusal.name, 'name', 'NoReviewerName')
                .having(planningFailureWords, 'words', contains('too long')),
          ),
        );
        machine.tasksFault = const VarlinkDisconnected('the tunnel closed');
        final unread = reviewer('00000000-0000-4000-8000-0000000006c2', 'porelo');
        await expectLater(
          starts()(MockPlanningSource('planner'), 'demo', 'ST617', unread),
          throwsA(isA<PlanningRefusal>()),
        );

        expect(machine.started, isEmpty);
        expect([odd, unread].where((each) => settings.planningOfferHanded(each.offer!)), isEmpty);
      },
    );

    // Harm: two reviewers started at once read the same tasks and the second takes up the first's task.
    test('two reviewers of one repository started at once get two names', () async {
      PlanningTaskOrder reviewer(String offer) => PlanningTaskOrder.from(
        workOrder(reviewerRole, {
          'offer': offer,
          'repository': 'porelo',
          'issues': ['porelo#617'],
          'agent': 'claude',
          'model': 'opus',
          'mode': 'AGENT',
          'prompt': 'Review.',
        }),
      );
      final held = Completer<void>();
      machine.holdStart = held;
      final window = starts();
      final first = window(
        MockPlanningSource('planner'),
        'demo',
        'ST617',
        reviewer('00000000-0000-4000-8000-0000000006d1'),
      );
      final second = window(
        MockPlanningSource('planner'),
        'demo',
        'ST618',
        reviewer('00000000-0000-4000-8000-0000000006d2'),
      );
      await pumpEventQueue();
      held.complete();
      await Future.wait([first, second]);

      expect(machine.started.map((each) => each['task']), unorderedEquals(['porelo-reviewer', 'porelo-reviewer-2']));
    });

    // Harm: the offer of a started task is lost, so its end cannot be reported against it.
    test('an order\'s offer is kept beside the machine and the container it started in', () async {
      final order = (await plannedOrders()).first;

      final started = await starts()(MockPlanningSource('planner'), 'demo', 'ST291', order);

      expect(machine.started.single, isNot(contains('task')), reason: 'an author takes the repository\'s name');
      expect(order.offer, isNotNull);
      final again = Settings(store);
      await again.load();
      expect(again.planningOffer('laptop', started.container), order.offer);
    });

    // Harm: a refused start reads as a started task, or its reason is replaced by the window's own words.
    test('a refusal by Start is a planning refusal in the machine\'s words, and keeps no offer', () async {
      final order = (await plannedOrders()).first;
      machine.answer = const StartProgress(
        container: 'porelo-demo-porelo',
        exitCode: 1,
        action: StartAction.running,
        output: ['porelo: the task porelo-demo-porelo is already running'],
      );

      await expectLater(
        starts()(MockPlanningSource('planner'), 'demo', 'ST291', order),
        throwsA(
          isA<PlanningRefusal>().having(
            planningFailureWords,
            'words',
            contains('porelo: the task porelo-demo-porelo is already running'),
          ),
        ),
      );
      expect(settings.planningOffer('laptop', 'porelo-demo-porelo'), isNull);
    });

    // Harm: a start that made its container and then failed reads as a started task, and its reason is lost.
    test('a start that made its task but failed is a planning refusal in its words, and keeps no offer', () async {
      final order = (await plannedOrders()).first;
      machine.answer = const StartProgress(
        container: 'porelo-demo_porelo',
        exitCode: 70,
        action: StartAction.create,
        output: ['porelo: the agent could not be started'],
      );

      await expectLater(
        starts()(MockPlanningSource('planner'), 'demo', 'ST291', order),
        throwsA(
          isA<PlanningRefusal>()
              .having((refusal) => refusal.name, 'name', 'StartRefused')
              .having(planningFailureWords, 'words', contains('porelo: the agent could not be started')),
        ),
      );
      expect(settings.planningOffer('laptop', 'porelo-demo_porelo'), isNull);
    });

    // Harm: a named refusal of the machine reaches the screen as a crash or a generic failure.
    test('a named refusal of the machine is a planning refusal with its name and words', () async {
      final order = (await plannedOrders()).first;
      machine.refusal = const VarlinkException('org.fuin.porelo.Tasks1.VaultLocked', {
        'detail': 'The vault is locked.',
      });

      await expectLater(
        starts()(MockPlanningSource('planner'), 'demo', 'ST291', order),
        throwsA(
          isA<PlanningRefusal>()
              .having((refusal) => refusal.name, 'name', 'VaultLocked')
              .having(planningFailureWords, 'words', contains('The vault on laptop is locked')),
        ),
      );
    });

    // Harm: the board says Needs you offers a sign-in that it does not offer, and the person looks for it in vain.
    test('a start refused for a sign-in says Needs you offers it only where the offer answered that it does', () async {
      final order = (await plannedOrders()).first;
      machine.refusal = const VarlinkException('org.fuin.porelo.Tasks1.SignInNeeded', {'agent': 'claude'});
      final told = <String>[];
      Future<String> refusedWith(bool offered) async {
        final hook = starts()
          ..onSignInNeeded = (on, backend, agent, label) {
            told.add('${on.name}/$agent/$label');
            return offered;
          };
        try {
          await hook(MockPlanningSource('planner'), 'demo', 'ST291', order);
        } on PlanningRefusal catch (refusal) {
          return planningFailureWords(refusal);
        }
        fail('Start was not refused');
      }

      final notOffered = await refusedWith(false);
      expect(notOffered, contains('Claude Code is not signed in on laptop'));
      expect(notOffered, isNot(contains('Needs you')));
      // The offer was handed to Start once: the second start is another window's, with its own settings.
      settings = Settings(MemorySettingsStore());
      await settings.load();
      expect(await refusedWith(true), contains('Needs you offers its sign-in'));
      expect(told, ['laptop/claude/Claude Code', 'laptop/claude/Claude Code']);
    });

    // Harm: a person who pressed Start sees nothing while the machine prepares, and presses again or waits blind; a
    // start nobody pressed takes the page from what the person does; the planner hears of one start twice.
    group('what Start says on the way runs as an operation of the window', () {
      const step = StartStep(step: 'IMAGE', state: 'RUNNING', text: 'Building the image', waitingOn: '', cause: '');
      late Operations operations;
      late List<String> opened;

      setUp(() {
        operations = Operations(saveDelay: Duration.zero);
        opened = <String>[];
        machine.says = const <StartEvent>[step, StartLine('image built')];
      });

      tearDown(() => operations.dispose());

      WindowTaskStarts watched() => starts()
        ..operations = operations
        ..openOperation = opened.add;

      test('a pressed start opens it with what Start said, done once the task stands, and answers once', () async {
        final order = (await plannedOrders()).first;

        final started = await watched().pressed(MockPlanningSource('planner'), 'demo', 'ST291', order);
        await pumpEventQueue();

        final operation = operations.all.single;
        expect(opened, [operation.id], reason: 'opened at once, for the press');
        expect(operation.steps['IMAGE']?.text, 'Building the image');
        expect(operation.output, ['image built']);
        expect(operation.state, OperationState.succeeded);
        expect(operation.machine, 'laptop');
        expect(started.container, 'porelo-demo-${order.repository}');
        expect(machine.started, hasLength(1), reason: 'one start, answered once');
      });

      test('a start nobody pressed is only listed', () async {
        final order = (await plannedOrders()).first;

        await watched()(MockPlanningSource('planner'), 'demo', 'ST291', order);
        await pumpEventQueue();

        expect(operations.all, hasLength(1));
        expect(opened, isEmpty, reason: 'a start the planner ordered after a report opens nothing');
      });

      test('a start refused after it said something ends its operation in the refusal\'s words', () async {
        final order = (await plannedOrders()).first;
        machine.refusal = const VarlinkException('org.fuin.porelo.Tasks1.SignInNeeded', {'agent': 'claude'});

        await expectLater(
          watched().pressed(MockPlanningSource('planner'), 'demo', 'ST291', order),
          throwsA(isA<PlanningRefusal>()),
        );
        await pumpEventQueue();

        final operation = operations.all.single;
        expect(operation.failed, isTrue);
        expect(operation.summary, startsWith('Claude Code is not signed in on laptop'));
      });

      // Harm: a fault of the window's own while Start answers leaves its operation running for ever.
      test('a start that breaks in the window after it said something ends its operation as failed', () async {
        final order = (await plannedOrders()).first;
        machine.fault = StateError('the window broke');

        await expectLater(
          watched().pressed(MockPlanningSource('planner'), 'demo', 'ST291', order),
          throwsA(isA<StateError>()),
        );
        await pumpEventQueue();

        final operation = operations.all.single;
        expect(operation.running, isFalse, reason: 'never left running');
        expect(operation.failed, isTrue);
        expect(operation.summary, contains('the window broke'));
      });

      test('a start refused before it said anything makes no operation: the board alone says it', () async {
        final order = (await plannedOrders()).first;
        machine
          ..says = const <StartEvent>[]
          ..refusal = const VarlinkException('org.fuin.porelo.Tasks1.VaultLocked');

        await expectLater(
          watched().pressed(MockPlanningSource('planner'), 'demo', 'ST291', order),
          throwsA(isA<PlanningRefusal>()),
        );

        expect(operations.all, isEmpty);
      });
    });

    // Harm: a planner's order runs twice, as two agents on the same work.
    test('an offer handed to Start before is refused, and nothing is started again', () async {
      final order = (await plannedOrders()).first;
      final source = MockPlanningSource('planner');
      await starts()(source, 'demo', 'ST291', order);

      await expectLater(starts()(source, 'demo', 'ST291', order), throwsA(isA<PlanningRefusal>()));
      expect(machine.started, hasLength(1));
    });

    // Harm: a task is started on no machine, or on one the person did not watch.
    test('no machine to start on is refused, and nothing is started', () async {
      final order = (await plannedOrders()).first;

      await expectLater(
        starts(on: null)(MockPlanningSource('planner'), 'demo', 'ST291', order),
        throwsA(isA<PlanningRefusal>()),
      );
      expect(machine.started, isEmpty);
    });

    // Harm: a discussion starts with an agent the person never chose, or as an ordinary task that may push.
    test('a discussion asks the person for agent and model and starts over every repository, read only', () async {
      final order = discussionOrder();
      final hook = starts();
      final asked = <(Machine, String, PlanningTaskOrder)>[];
      hook.chooseDiscussion = (machine, project, task) async {
        asked.add((machine, project, task));
        return (agent: 'pi', model: 'z-ai/glm-5.3-flash');
      };

      final started = await hook(MockPlanningSource('planner'), 'demo', '', order);

      expect(asked.single, (laptop, 'demo', order));
      expect(machine.started, isEmpty, reason: 'no repository is started on its own');
      expect(machine.discussed.single, {
        'project': 'demo',
        'agent': 'pi',
        'model': 'z-ai/glm-5.3-flash',
        'mode': 'AGENT',
        'prompt': order.prompt,
        'callerKey': order.offer!,
      });
      expect(started.container, 'porelo-demo-discussion');
      expect(started.task, 'discussion');
      expect(hook.startedOn('demo', started.container), laptop);
    });

    // Harm: a discussion the person turned away starts all the same, or uses up its offer.
    test('a discussion the person turns away starts nothing and keeps its offer unhanded', () async {
      final order = discussionOrder();
      final hook = starts()..chooseDiscussion = (machine, project, task) async => null;

      await expectLater(
        hook(MockPlanningSource('planner'), 'demo', '', order),
        throwsA(isA<PlanningRefusal>().having((refusal) => refusal.name, 'name', 'NotStarted')),
      );
      expect(machine.discussed, isEmpty);
      expect(settings.planningOfferHanded(order.offer!), isFalse);
    });

    // Harm: a discussion's offer is started twice, as two agents in the same talk.
    test('a discussion\'s offer is handed once, and a second start of it is refused', () async {
      final order = discussionOrder();
      final hook = starts()..chooseDiscussion = (machine, project, task) async => (agent: 'pi', model: 'm');
      await hook(MockPlanningSource('planner'), 'demo', '', order);

      await expectLater(hook(MockPlanningSource('planner'), 'demo', '', order), throwsA(isA<PlanningRefusal>()));
      expect(machine.discussed, hasLength(1));
    });

    // Harm: a machine that cannot read every repository fails as a crash, not in its own words.
    test('a machine that cannot start a discussion is a planning refusal in its words', () async {
      machine.refusal = const VarlinkException('org.fuin.porelo.Tasks1.NoRepositoryReadable', {
        'detail': 'No repository of demo can be read here.',
      });
      final hook = starts()..chooseDiscussion = (machine, project, task) async => (agent: 'pi', model: 'm');

      await expectLater(
        hook(MockPlanningSource('planner'), 'demo', '', discussionOrder()),
        throwsA(
          isA<PlanningRefusal>()
              .having((refusal) => refusal.name, 'name', 'NoRepositoryReadable')
              .having(planningFailureWords, 'words', contains('No repository of demo can be read here.')),
        ),
      );
    });

    // Harm: the person chooses an agent and a model for a discussion the machine cannot start, and the offer is used up.
    test(
      'a machine that cannot start a discussion is refused before the person is asked, its offer unhanded',
      () async {
        machine.noDiscussion = 'It needs a newer Porelo.';
        final order = discussionOrder();
        var asked = false;
        final hook = starts()
          ..chooseDiscussion = (machine, project, task) async {
            asked = true;
            return (agent: 'pi', model: 'm');
          };

        await expectLater(
          hook(MockPlanningSource('planner'), 'demo', '', order),
          throwsA(
            isA<PlanningRefusal>()
                .having((refusal) => refusal.name, 'name', 'NoDiscussion')
                .having(planningFailureWords, 'words', contains('It needs a newer Porelo.')),
          ),
        );
        expect(asked, isFalse);
        expect(machine.discussed, isEmpty);
        expect(settings.planningOfferHanded(order.offer!), isFalse);
      },
    );

    // Harm: the person chose for one machine, and the discussion starts on another, or on one no longer watched.
    test('a machine that no longer carries the project once the person chose starts nothing', () async {
      final order = discussionOrder();
      Machine? carrying = laptop;
      final hook =
          WindowTaskStarts(
              machineFor: (_) => carrying,
              backendOf: (_) => machine,
              settings: settings,
              providerOf: (_) => 'p',
            )
            ..chooseDiscussion = (machine, project, task) async {
              carrying = builder;
              return (agent: 'pi', model: 'm');
            };

      await expectLater(
        hook(MockPlanningSource('planner'), 'demo', '', order),
        throwsA(isA<PlanningRefusal>().having((refusal) => refusal.name, 'name', 'NoMachine')),
      );
      expect(machine.discussed, isEmpty);
      expect(settings.planningOfferHanded(order.offer!), isFalse);
    });

    // Harm: a discussion starts and the person is never shown its session, so nobody leads the talk.
    test('a started discussion is told with the task the machine lists for it', () async {
      final shown = <(Machine, String)>[];
      final hook = starts()
        ..chooseDiscussion = ((machine, project, task) async => (agent: 'pi', model: 'm'))
        ..onDiscussionStarted = (machine, task) => shown.add((machine, task.name));

      await hook(MockPlanningSource('planner'), 'demo', '', discussionOrder());

      expect(shown, [(laptop, 'porelo-demo-discussion')]);
    });

    // Harm: the end of a discussion is reported to a story it does not belong to.
    test('a discussion is kept as no story\'s task', () async {
      final order = discussionOrder();
      final hook = starts()..chooseDiscussion = (machine, project, task) async => (agent: 'pi', model: 'm');

      final started = await hook(MockPlanningSource('planner'), 'demo', '', order);

      expect(settings.planningOffer('laptop', started.container), isNull);
    });
  });
}

/// A planner's order to discuss an idea: no repository, no issue, the person driving it, a result file to hand back.
PlanningTaskOrder discussionOrder({String offer = '00000000-0000-4000-8000-00000000d15c'}) => PlanningTaskOrder.from(
  discussionOrderOf({
    'offer': offer,
    'issues': <String>[],
    'agent': 'codex',
    'model': 'mock-model',
    'mode': 'AGENT',
    'prompt': 'Discuss this idea with the person, change nothing, and once they agree report it as an idea.',
  }),
);

/// The tasks a planner orders for ST291's analysis, each with an offer and a prompt of its own.
Future<List<PlanningTaskOrder>> plannedOrders() async {
  final source = MockPlanningSource('planner');
  final proposal = await source.proposeStoryWork('demo', 'ST291', 'In analysis');
  final board = await source.stories('demo');
  final request = StoryWorkRequest(
    project: 'demo',
    story: 'ST291',
    to: 'In analysis',
    mode: proposal.modes.first,
    seen: board.versionsOf({'ST291'}),
    subAgents: [
      for (final repo in proposal.repositories)
        for (final sub in repo.subAgents) StoryWorkChoice(repository: repo.repository, name: sub.id, choice: 'DROP'),
    ],
    repositories: [
      for (final repo in proposal.repositories)
        StoryWorkMainAgent(repository: repo.repository, agent: repo.agent, model: repo.model),
    ],
    proposedRepositories: proposal.repositories,
    comment: 'Only the main agents work on it.',
    readingRounds: proposal.readingRounds,
  );
  final served = await source.startStoryWork(request);
  return StoryWorkOrder.from(
    {
      'revision': served.revision,
      'tasks': [
        for (final (index, task) in served.tasks.indexed)
          workOrder(task.role!.toJson(), {
            'offer': '00000000-0000-4000-8000-${'$index'.padLeft(12, '0')}',
            'repository': task.repository,
            'issues': task.issues,
            'agent': task.agent,
            'model': task.model,
            'mode': task.mode,
            'prompt': '  Work on ${task.repository}.\n',
          }),
      ],
    },
    request: request,
    proposal: proposal,
  ).tasks;
}

/// A machine whose Start answers what a test sets, and lists each container it made under its repository's name.
class _Starting extends Fake implements FleetBackend {
  final started = <Map<String, Object>>[];
  StartProgress? answer;
  VarlinkException? refusal;
  final _listed = <Task>[];

  /// What reading the tasks throws, where set.
  Object? tasksFault;

  /// Held until completed: Start waits for it before it answers.
  Completer<void>? holdStart;

  /// Lists [task] on the machine, as one that stood before.
  void list(Task task) => _listed.add(task);

  /// What breaks in the window while Start answers, after it said [says]: no refusal of the machine's.
  Object? fault;

  /// What Start says on the way, before it answers.
  List<StartEvent> says = const <StartEvent>[];

  @override
  String get label => 'laptop';

  @override
  Future<StartProgress> startOrdered({
    required String project,
    required String repository,
    required String agent,
    required String model,
    required Mode mode,
    required String prompt,
    required StartParts parts,
    String? callerKey,
    void Function(StartEvent event)? onEvent,
    String? result,
    Map<String, String> given = const {},
    TrackedWork? work,
    String? task,
  }) async {
    says.forEach(onEvent ?? (_) {});
    if (fault case final fault?) throw fault;
    if (refusal case final refusal?) throw refusal;
    started.add({
      'project': project,
      'repository': repository,
      'agent': agent,
      'model': model,
      'mode': mode.name,
      'prompt': prompt,
      'result': ?result,
      if (parts.readOnly) 'readOnly': true,
      if (parts.allRepositories) 'allRepositories': true,
      if (parts.noGate) 'noGate': true,
      if (given.isNotEmpty) 'given': given,
      'work': ?work,
      'rights': parts.rights,
      'projectServices': parts.projectServices,
      if (parts.readLanded.isNotEmpty) 'readLanded': parts.readLanded,
      'writeAs': ?parts.writeAs,
      'place': ?parts.place,
      'task': ?task,
    });
    await holdStart?.future;
    final container = 'porelo-$project-${task ?? repository}';
    final answer = this.answer ?? StartProgress(container: container, exitCode: 0, action: StartAction.create);
    if (answer.action?.starts ?? false) {
      _listed.add(Task.from({'name': container, 'task': task ?? repository, 'project': project, 'running': true}));
    }
    return answer;
  }

  final discussed = <Map<String, Object>>[];

  @override
  Future<StartProgress> startDiscussion({
    required String project,
    required String agent,
    required String model,
    required Mode mode,
    required String prompt,
    required StartParts parts,
    String? callerKey,
    void Function(StartEvent event)? onEvent,
  }) async {
    if (refusal case final refusal?) throw refusal;
    discussed.add({
      'project': project,
      'agent': agent,
      'model': model,
      'mode': mode.name,
      'prompt': prompt,
      'callerKey': ?callerKey,
    });
    final container = 'porelo-$project-discussion';
    _listed.add(Task.from({'name': container, 'task': 'discussion', 'project': project, 'running': true}));
    return StartProgress(container: container, exitCode: 0, action: StartAction.create);
  }

  @override
  Future<List<Task>> tasks() async {
    if (tasksFault case final fault?) throw fault;
    return List.of(_listed);
  }

  @override
  Future<AgentsOnTheMachine> agentsOn() async => (
    agents: const <Agent>[
      Agent(name: 'claude', label: 'Claude Code', binary: '', version: '', from: '', allowedDomains: <String>[]),
    ],
    failures: const <String, String>{},
    shadowed: const <ShadowedAgent>[],
  );

  /// Why this machine cannot start a discussion, or null where it can.
  String? noDiscussion;

  @override
  Future<String?> whyNoDiscussion() async => noDiscussion;
}
