import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/step/the_machine_has_the_project_default.dart';
import '../features/support/world.dart';
import '../support/said.dart';

const _shop = '/home/rowan/src/shop';
const _origin = 'https://git.example.org/example/shop.git';
const _branch = 'fix/cart-session';
const _command = 'ssh-add /home/rowan/.ssh/id_ed25519';

String _url(int number) => 'https://git.example.org/example/shop/pulls/$number';

OpenPullRequest _pull(int number, {String? by}) =>
    OpenPullRequest(number, url: _url(number), title: 'Keep the cart', target: 'main', reviewedBy: by);

/// The task of Default called [name], in [securityClass], its agent ended.
Task _reviewer(String name, String securityClass) => Task.from(
  said(contract.Task.fromJson, <String, dynamic>{
    ...wire(World.work.first),
    'name': 'porelo-default-$name',
    'task': name,
    'project': defaultProject,
    'securityClass': securityClass,
    'running': false,
  }),
);

/// Start work in Default, on its repositories, with a checkout chosen whose branch has [open]; [entered] where Default
/// holds the checkout already.
Future<void> _open(
  WidgetTester tester,
  List<OpenPullRequest> open, {
  List<Task> tasks = const <Task>[],
  bool entered = false,
  String origin = _origin,
}) async {
  await World.startBackend(tasks);
  await theMachineHasTheProjectDefault(tester);
  await World.startApp(tester);
  if (entered) {
    World.backend.inDefault = const <DefaultRepository>[
      DefaultRepository(name: 'shop', upstream: _shop, checkout: _shop, source: 'CHECKOUT'),
    ];
  }
  World.backend.sources
    ..putACheckout(_shop, branch: _branch, origin: origin, central: _origin)
    ..branches[_origin] = <String>['main', _branch]
    ..defaults[_origin] = 'main'
    ..openPages[_branch] = [open];
  World.shell.goTo(Section.work);
  await World.settle(tester);
  await tester.tap(find.byKey(const Key('new-work')));
  await World.settle(tester);
  await World.chooseWhereItRuns(tester, project: defaultProject);
  await World.chooseACheckout(tester, _shop);
  await World.settle(tester);
}

Future<void> _press(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key).last);
  await World.settle(tester);
  await tester.tap(find.byKey(key).last);
  await World.settle(tester);
}

const _guarded = Key('class-guarded');
const _online = Key('class-online');

Future<void> _pick(WidgetTester tester, int number) async {
  await _press(tester, const Key('review-pull-request'));
  await _press(tester, ValueKey<String>('review-pull-request $number'));
}

/// The class marked as chosen: whether it is online.
bool? _chosen(WidgetTester tester) => tester
    .widget<RadioGroup<bool>>(find.ancestor(of: find.byKey(_online), matching: find.byType(RadioGroup<bool>)))
    .groupValue;

bool _canBeChosen(WidgetTester tester, Key key) => tester.widget<RadioListTile<bool>>(find.byKey(key)).enabled ?? true;

/// From the repositories to the last step, with an agent chosen.
Future<void> _toTheEnd(WidgetTester tester) async {
  await World.toStartStep(tester, StartPage.task);
  await _press(tester, const Key('start-agent'));
  await _press(tester, const ValueKey<String>('start-agent-choice an-agent'));
  await _press(tester, const Key('wizard-next'));
}

void main() {
  // Harm: the choice goes away once a pull request is picked, so no review can be online.
  testWidgets('with a pull request picked both classes are offered in a review\'s words, guarded first', (
    tester,
  ) async {
    await _open(tester, [_pull(128)]);
    await _pick(tester, 128);
    expect(find.text('Its comments wait for your release and its commits for your approval.'), findsOneWidget);
    expect(
      find.text(
        'Comments signed with the task’s key go out at once; an unsigned one waits for you. The agent may change no '
        'code.',
      ),
      findsOneWidget,
    );
    expect(_chosen(tester), isFalse);
    expect((_canBeChosen(tester, _guarded), _canBeChosen(tester, _online)), (true, true));
    expect(find.byKey(const Key('review-class-kept')), findsNothing);
  });

  // Harm: the review starts in another class than the one chosen.
  for (final online in const <bool>[false, true]) {
    testWidgets('the review starts ${online ? 'online' : 'guarded'} as chosen, and the last step says so', (
      tester,
    ) async {
      await _open(tester, [_pull(128)]);
      await _pick(tester, 128);
      await _press(tester, _online);
      if (!online) await _press(tester, _guarded);
      await _toTheEnd(tester);
      expect(find.text('What waits'), findsNothing);
      expect(find.text('Class'), findsOneWidget);
      expect(
        find.text(
          online
              ? 'Online: comments signed with the task’s key go out at once, an unsigned one waits, and the agent may '
                    'change no code.'
              : 'Guarded: the agent’s comments wait for your release and its commits for your approval.',
        ),
        findsOneWidget,
      );
      await _press(tester, const Key('start-go'));
      expect(World.backend.reviewsStarted.single.online, online);
    });
  }

  // Harm: a review from a checkout with no central forge cannot be online, though its pull request names its forge.
  testWidgets('online needs no central forge of the checkout while a pull request is picked', (tester) async {
    await _open(tester, [_pull(128)]);
    World.backend.sources.putACheckout(_shop, branch: _branch, origin: _origin, central: '');
    await World.chooseACheckout(tester, _shop);
    await World.settle(tester);
    expect(_canBeChosen(tester, _online), isFalse);
    await _pick(tester, 128);
    await _press(tester, _online);
    expect(_chosen(tester), isTrue);
  });

  // Harm: online chosen for one pull request, or for ordinary work, is taken over by the next without a word.
  testWidgets('another pull request, and work in place of a review, start at guarded again', (tester) async {
    await _open(tester, [_pull(131), _pull(128)]);
    await _press(tester, _online);
    await _pick(tester, 128);
    expect(_chosen(tester), isFalse);
    await _press(tester, _online);
    await _pick(tester, 131);
    expect(_chosen(tester), isFalse);
    await _press(tester, _online);
    await _press(tester, const Key('review-pull-request'));
    await _press(tester, const Key('review-none'));
    expect(_chosen(tester), isFalse);
    expect(World.starting.online, isFalse);
  });

  // Harm: the window lets the person choose what the machine then refuses, or starts the second review in no class.
  for (final (name, online) in const <(String, bool)>[('guarded', false), ('online', true)]) {
    testWidgets('a task that is $name shows its class, fixed, and reviews again in it', (tester) async {
      await _open(tester, [_pull(128, by: 'review-128')], tasks: [_reviewer('review-128', name)]);
      await _pick(tester, 128);
      expect(_chosen(tester), online);
      expect((_canBeChosen(tester, _guarded), _canBeChosen(tester, _online)), (false, false));
      expect(
        find.text(
          'review-128 reviewed it before and is $name. A task keeps its class, so another review by it cannot change '
          'that.',
        ),
        findsOneWidget,
      );
      await _press(tester, online ? _guarded : _online);
      expect(_chosen(tester), online);
      await _toTheEnd(tester);
      await _press(tester, const Key('start-go'));
      expect(World.backend.reviewsStarted.single.online, online);
    });
  }

  // Harm: a class nobody knows is shown as guarded.
  testWidgets('a task whose class is not known is said so, and the choice stays open', (tester) async {
    await _open(tester, [_pull(128, by: 'review-128')], tasks: [_reviewer('review-128', '')]);
    await _pick(tester, 128);
    expect(
      tester.widget<Text>(find.byKey(const Key('review-class-kept'))).data,
      allOf(contains('not known'), contains('review-128')),
    );
    expect((_canBeChosen(tester, _guarded), _canBeChosen(tester, _online)), (true, true));
  });

  // Harm: an online review nobody can certify is offered as ready, and the person learns why only from its failure.
  for (final again in const <bool>[false, true]) {
    testWidgets(
      'a missing key stands under the choice with its command${again ? ', for a task that is online too' : ''}',
      (tester) async {
        await _open(
          tester,
          [_pull(128, by: again ? 'review-128' : null)],
          tasks: [if (again) _reviewer('review-128', 'online')],
          entered: true,
        );
        World.backend.noKeyCertifies = true;
        await _pick(tester, 128);
        if (!again) {
          expect(find.byKey(const Key('not-ready')), findsNothing);
          await _press(tester, _online);
        }
        final reason = find.byKey(const Key('not-ready'));
        expect(tester.widget<Text>(reason).data, contains('no Ed25519 key'));
        expect(tester.getTopLeft(reason).dy, greaterThan(tester.getBottomLeft(find.byKey(_online)).dy));
        expect(find.text(_command), findsOneWidget);
        expect((World.backend.askedOnline.last, World.backend.askedReviewOf.last), (true, _url(128)));
        expect(World.starting.ready, isFalse);

        World.backend.noKeyCertifies = false;
        await _press(tester, const Key('start-ask-again'));
        expect(find.byKey(const Key('not-ready')), findsNothing);
        await _toTheEnd(tester);
        await _press(tester, const Key('start-go'));
        expect(World.backend.reviewsStarted.single.online, isTrue);
      },
    );
  }

  // Harm: guarded, which needs no key, stays held by what online lacks.
  testWidgets('guarded chosen again, the missing key holds nothing', (tester) async {
    await _open(tester, [_pull(128)], entered: true);
    World.backend.noKeyCertifies = true;
    await _pick(tester, 128);
    await _press(tester, _online);
    expect(find.byKey(const Key('not-ready')), findsOneWidget);
    await _press(tester, _guarded);
    expect(find.byKey(const Key('not-ready')), findsNothing);
    await _toTheEnd(tester);
    await _press(tester, const Key('start-go'));
    expect(World.backend.reviewsStarted.single.online, isFalse);
  });

  // Harm: the machine judges online on a repository of Default alone, so a review of a checkout it does not hold yet
  // would be held for good by an answer about the question.
  testWidgets('a checkout Default does not hold is not asked about as online', (tester) async {
    await _open(tester, [_pull(128)]);
    await _pick(tester, 128);
    await _press(tester, _online);
    await _toTheEnd(tester);
    expect(World.backend.askedOnline, isNot(contains(true)));
    await _press(tester, const Key('start-go'));
    expect(World.backend.reviewsStarted.single.online, isTrue);
  });

  // Harm: an online review, which changes no code, waits for the address of a subtree nothing of it reaches.
  testWidgets('an online review of a checkout with subtrees waits for none of their addresses', (tester) async {
    await _open(tester, [_pull(128)]);
    World.backend.sources.hold(
      _shop,
      const Subtree(
        directory: 'lib',
        address: 'https://git.example.org/example/lib.git',
        addressFrom: 'remote',
        remote: 'lib',
        branch: 'main',
        split: 'c1',
        squashed: true,
        moved: true,
      ),
    );
    await World.chooseACheckout(tester, _shop);
    await World.settle(tester);
    await _pick(tester, 128);
    await _press(tester, _online);
    expect(World.starting.subtreesProblem?.call(), isNull);
    await _toTheEnd(tester);
    await _press(tester, const Key('start-go'));
    expect(World.backend.reviewsStarted.single.online, isTrue);
  });

  // Harm: why the review did not start stands in an operation's output, away from the choice that has to change.
  testWidgets('a start refused for the missing key opens the form again, the reason under the choice', (tester) async {
    await _open(tester, [_pull(128)]);
    await _pick(tester, 128);
    await _press(tester, _online);
    await _toTheEnd(tester);
    await _press(tester, const Key('start-go'));
    World.backend.launch.addError(
      const OperationFailed(65, reason: 'certification_refused', said: 'your SSH agent holds none; run $_command'),
    );
    await World.settle(tester);
    expect(_chosen(tester), isTrue);
    final reason = find.byKey(const Key('start-refused-late'));
    expect(tester.widget<Text>(reason).data, allOf(contains('No review was started'), contains(_command)));
    // Once, under the choice: beside Next it would push the choice off the step.
    expect(find.textContaining(_command), findsOneWidget);
    expect(tester.widget<Text>(reason).data, isNot(matches(RegExp(r'\. [a-z]'))));
    expect(tester.getTopLeft(reason).dy, greaterThan(tester.getBottomLeft(find.byKey(_online)).dy));
    // Once told it holds nothing: the next start asks the machine anew.
    expect(tester.widget<FilledButton>(find.byKey(const Key('wizard-next'))).onPressed, isNotNull);
    await _toTheEnd(tester);
    await _press(tester, const Key('start-go'));
    expect([for (final each in World.backend.reviewsStarted) each.online], [true, true]);
  });

  // Harm: the machine holds the checkout, the key was added since, and the start stays held by the answer before that.
  testWidgets('a key added after the refusal is found by going on alone', (tester) async {
    await _open(tester, [_pull(128)], entered: true);
    await _pick(tester, 128);
    await _press(tester, _online);
    await _toTheEnd(tester);
    await _press(tester, const Key('start-go'));
    World.backend.noKeyCertifies = true;
    World.backend.launch.addError(const OperationFailed(65, reason: 'certification_refused'));
    await World.settle(tester);
    expect(find.byKey(const Key('start-refused-late')), findsOneWidget);
    expect(find.byKey(const Key('not-ready')), findsNothing);
    World.backend.noKeyCertifies = false;
    await _toTheEnd(tester);
    await _press(tester, const Key('start-go'));
    expect(World.backend.reviewsStarted, hasLength(2));
  });

  // Harm: the reason and its button stand below the fold, and the person sees a choice that does not work.
  for (final late in const <bool>[false, true]) {
    testWidgets('the reason ${late ? 'of a refused start' : 'of the machine'} is scrolled to whole', (tester) async {
      await _open(tester, [_pull(128)], entered: !late);
      World.backend.noKeyCertifies = !late;
      await _pick(tester, 128);
      await _press(tester, _online);
      if (late) {
        await _toTheEnd(tester);
        await _press(tester, const Key('start-go'));
        World.backend.launch.addError(
          OperationFailed(65, reason: 'certification_refused', said: 'your SSH agent holds none; ' * 8),
        );
        await World.settle(tester);
      }
      expect(find.byKey(Key(late ? 'start-refused-late' : 'not-ready')).hitTestable(), findsOneWidget);
      expect(find.byKey(Key(late ? 'start-try-again' : 'start-ask-again')).hitTestable(), findsOneWidget);
      if (late) {
        await _press(tester, const Key('start-try-again'));
        expect(find.byKey(const Key('start-refused-late')), findsNothing);
      }
    });
  }

  // Harm: the start is held, and the reason stands two steps away from the choice that has to change.
  for (final outcome in const <StartOutcome>[StartOutcome.onlineRefused, StartOutcome.forgeCredentialMissing]) {
    testWidgets('${outcome.name} stands under the choice, once, its addresses cleaned', (tester) async {
      await _open(tester, [_pull(128)], entered: true);
      World.backend.ofOnlineWork = Readiness(
        ready: false,
        outcome: outcome,
        agent: '',
        provider: '',
        credential: '',
        detail: 'not at https://rowan:a-made-up-word@git.example.org/shop',
      );
      await _pick(tester, 128);
      await _press(tester, _online);
      final reason = find.byKey(const Key('not-ready'));
      expect(reason, findsOneWidget);
      expect(tester.getTopLeft(reason).dy, greaterThan(tester.getBottomLeft(find.byKey(_online)).dy));
      expect(find.textContaining('git.example.org/shop'), findsWidgets);
      expect(find.textContaining('a-made-up-word'), findsNothing);
      await World.toStartStep(tester, StartPage.task);
      expect(reason, findsNothing);
      expect(World.starting.ready, isFalse);
      expect(find.textContaining('go back to Repositories'), findsOneWidget);
      expect(find.textContaining('a-made-up-word'), findsNothing);
    });
  }

  // Harm: the task that was online is gone, and a new review goes out online though nobody chose it.
  group('once no task keeps the class the form took over', () {
    testWidgets('a new list of tasks brings Guarded back', (tester) async {
      final tasks = <Task>[_reviewer('review-128', 'online')];
      await _open(tester, [_pull(128, by: 'review-128')], tasks: tasks);
      await _pick(tester, 128);
      expect(_chosen(tester), isTrue);
      tasks.clear();
      await World.starting.readTheAgentsAgain();
      await World.settle(tester);
      expect(_chosen(tester), isFalse);
    });

    testWidgets('a new list of pull requests does so too, and what the person chose stays', (tester) async {
      await _open(tester, [], tasks: [_reviewer('review-128', 'online')]);
      final more = Completer<void>();
      World.backend.sources
        ..openPages[_branch] = [
          [_pull(128, by: 'review-128')],
          [],
        ]
        ..held['CheckoutPullRequests 1'] = more;
      await World.chooseACheckout(tester, _shop);
      await World.settle(tester);
      await _pick(tester, 128);
      expect(_chosen(tester), isTrue);
      more.completeError(StateError('the machine stopped'));
      await World.settle(tester);
      World.backend.sources
        ..held.clear()
        ..openPages[_branch] = [
          [_pull(128)],
        ];
      await _press(tester, const Key('review-pull-request'));
      await _press(tester, const Key('review-again'));
      // Closed again without another pick.
      await _press(tester, const Key('review-pull-request'));
      expect(find.byKey(const Key('review-none')), findsNothing);
      expect(find.text('An agent reviews #128 into main'), findsOneWidget);
      expect(find.byKey(const Key('review-class-kept')), findsNothing);
      expect((_chosen(tester), _canBeChosen(tester, _online)), (false, true));
      await _press(tester, _online);
      expect(_chosen(tester), isTrue);
      await World.starting.readTheAgentsAgain();
      await World.settle(tester);
      expect(_chosen(tester), isTrue);
    });

    testWidgets('a form opened again after a failed start brings Guarded back', (tester) async {
      final tasks = <Task>[_reviewer('review-128', 'online')];
      await _open(tester, [_pull(128, by: 'review-128')], tasks: tasks);
      await _pick(tester, 128);
      await _toTheEnd(tester);
      await _press(tester, const Key('start-go'));
      expect(World.backend.reviewsStarted.single.online, isTrue);
      tasks.clear();
      World.backend.sources.openPages[_branch] = [
        [_pull(128)],
      ];
      World.backend.launch.addError(const OperationFailed(65, reason: 'certification_refused'));
      await World.settle(tester);
      expect(find.text('An agent reviews #128 into main'), findsOneWidget);
      expect(_chosen(tester), isFalse);
    });
  });

  // Harm: the machine knows a task the window did not, and its refusal names neither it nor the class to choose.
  testWidgets('a start refused for the task\'s class names both, until the other one is chosen', (tester) async {
    await _open(tester, [_pull(128)]);
    await _pick(tester, 128);
    await _toTheEnd(tester);
    await _press(tester, const Key('start-go'));
    World.backend.launch.addError(
      const DaemonRefusal('ReviewKeepsClass', <String, dynamic>{
        'task': 'review-128',
        'securityClass': 'online',
        'detail': 'words nobody reads',
      }),
    );
    await World.settle(tester);
    final reason = find.byKey(const Key('start-refused-late'));
    expect(
      tester.widget<Text>(reason).data,
      allOf(contains('review-128'), contains('is online'), isNot(contains('words nobody reads'))),
    );
    expect(tester.widget<FilledButton>(find.byKey(const Key('wizard-next'))).onPressed, isNotNull);
    await _press(tester, _online);
    expect(reason, findsNothing);
    await _toTheEnd(tester);
    await _press(tester, const Key('start-go'));
    expect([for (final each in World.backend.reviewsStarted) each.online], [false, true]);
  });
}
