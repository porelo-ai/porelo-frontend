import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/default_sources.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/ui/default_start_view.dart';

import '../features/step/the_machine_has_the_project_default.dart';
import '../features/support/world.dart';

const _shop = '/home/rowan/src/shop';
const _origin = 'https://git.example.org/example/shop.git';
const _branch = 'fix/cart-session';

String _url(int number) => 'https://git.example.org/example/shop/pulls/$number';

final _toMain = OpenPullRequest(128, url: _url(128), title: 'Keep the cart', target: 'main');
final _toRelease = OpenPullRequest(131, url: _url(131), title: 'Keep it there too', target: 'release-1.0');

/// Start work in Default, on its repositories, with a checkout on [_branch] chosen.
Future<void> _open(
  WidgetTester tester,
  List<List<OpenPullRequest>> pages, {
  int? agents,
  String origin = _origin,
  String? branch = _branch,
  String? central,
  List<String> atTheOrigin = const <String>['main', _branch],
  bool notRead = false,
}) async {
  await World.startBackend(const <Task>[]);
  if (agents != null) World.backend.theAgentsItHas = World.backend.theAgentsItHas.take(agents).toList();
  await theMachineHasTheProjectDefault(tester);
  await World.startApp(tester);
  World.backend.sources
    ..putACheckout(_shop, branch: branch, origin: origin, central: central)
    ..branches[_origin] = atTheOrigin
    ..defaults[_origin] = 'main'
    ..openPages[_branch] = pages;
  if (notRead) {
    for (final call in ['RepositoryBranches', 'CheckoutPullRequests']) {
      World.backend.sources.failing[call] = const DaemonRefusal('Failed', {'message': 'no answer'});
    }
  }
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

DefaultSources _sources(WidgetTester tester) =>
    tester.widget<DefaultStartPanel>(find.byType(DefaultStartPanel)).sources;

const _field = Key('review-pull-request');

Future<void> _pick(WidgetTester tester, int number) async {
  await _press(tester, _field);
  await _press(tester, ValueKey<String>('review-pull-request $number'));
}

Finder _inTheField(String words) => find.descendant(of: find.byKey(_field), matching: find.textContaining(words));

void main() {
  Future<void> startOrdinaryWork(WidgetTester tester) async {
    await World.toStartStep(tester, StartPage.task);
    await tester.enterText(find.byKey(const Key('start-name')), 'cart-work');
    await World.settle(tester);
    await World.pressStart(tester);
  }

  testWidgets('none is picked at first, and the step is the one of ordinary work', (tester) async {
    await _open(tester, [
      [_toRelease, _toMain],
    ]);
    expect(_inTheField('None'), findsOneWidget);
    expect(find.byKey(const Key('review-said')), findsNothing);
    expect(find.text('Guarded'), findsOneWidget);
    await _press(tester, _field);
    expect(find.byKey(const Key('review-none')), findsOneWidget);
    expect(find.text('#131 into release-1.0'), findsOneWidget);
    expect(find.text('#128 into main'), findsOneWidget);
  });

  testWidgets('the one picked is reviewed, by its own address, with what the person adds', (tester) async {
    await _open(tester, [
      [_toRelease, _toMain],
    ]);
    await _pick(tester, 128);
    expect(find.text('An agent reviews #128 into main'), findsOneWidget);
    expect(find.textContaining('Into the checkout as porelo/<task>'), findsNothing);
    await World.toStartStep(tester, StartPage.task);
    expect(find.byKey(const Key('start-name')), findsNothing);
    expect(tester.widget<Text>(find.byKey(const Key('start-chosen'))).data, 'shop');
    expect(find.textContaining('The checkout in $_shop on $_branch'), findsOneWidget);
    await _press(tester, const Key('start-agent'));
    await _press(tester, const ValueKey<String>('start-agent-choice an-agent'));
    await tester.enterText(find.byKey(const Key('start-prompt')), ' Look at the payment. ');
    await World.settle(tester);
    await _press(tester, const Key('wizard-next'));
    expect(find.text('Review pull request #128 into main'), findsOneWidget);
    expect(find.text('shop · $_branch'), findsOneWidget);
    await _press(tester, const Key('start-go'));
    expect(World.backend.reviewsStarted, [
      (checkout: _shop, url: _url(128), agent: 'an-agent', text: 'Look at the payment.', online: false),
    ]);
    expect(World.backend.starts, isEmpty);
    // The machine puts the checkout into Default itself.
    expect(World.backend.checkoutsEntered, isEmpty);
  });

  testWidgets('the only agent installed reviews it, and is named before the start', (tester) async {
    await _open(tester, [
      [_toMain],
    ], agents: 1);
    await _pick(tester, 128);
    await World.toStartStep(tester, StartPage.task);
    expect(find.text('The machine chooses An Agent: it is the only one installed.'), findsOneWidget);
    await _press(tester, const Key('wizard-next'));
    await _press(tester, const Key('start-go'));
    expect(World.backend.reviewsStarted.single.agent, isNull);
  });

  testWidgets('back on none, the start is ordinary work again', (tester) async {
    await _open(tester, [
      [_toMain],
    ]);
    await _pick(tester, 128);
    await _press(tester, _field);
    await _press(tester, const Key('review-none'));
    expect(_inTheField('None'), findsOneWidget);
    expect(find.text('Guarded'), findsOneWidget);
    await World.toStartStep(tester, StartPage.task);
    expect(find.byKey(const Key('start-name')), findsOneWidget);
    await startOrdinaryWork(tester);
    expect(World.backend.startedFrom, [_branch]);
    expect(World.backend.reviewsStarted, isEmpty);
  });

  testWidgets('one reviewed now cannot be picked and says why, one reviewed before can', (tester) async {
    await _open(tester, [
      [
        OpenPullRequest(131, url: _url(131), target: 'main', reviewedBy: 'review-131', beingReviewed: true),
        OpenPullRequest(128, url: _url(128), target: 'main', reviewedBy: 'review-128'),
      ],
    ]);
    await _pick(tester, 131);
    expect(World.starting.reviewing, isNull);
    expect(find.text('review-131 reviews it now; wait until its agent has ended'), findsOneWidget);
    await _press(tester, const ValueKey<String>('review-pull-request 128'));
    expect(find.text('review-128 reviews #128 into main again'), findsOneWidget);
  });

  testWidgets('the open list says what is still read, then that none is open, and never holds the work', (
    tester,
  ) async {
    await _open(tester, [[]]);
    World.backend.sources.openPages.remove(_branch);
    final held = World.backend.sources.held['CheckoutPullRequests'] = Completer<void>();
    unawaited(_sources(tester).pullRequests.read());
    await tester.pump();
    await tester.tap(find.byKey(_field));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Reading the open pull requests…'), findsOneWidget);
    expect(tester.widget<ButtonStyleButton>(find.byKey(const Key('wizard-next'))).onPressed, isNotNull);
    held.complete();
    await World.settle(tester);
    expect(find.text('No pull request is open from $_branch.'), findsOneWidget);
  });

  testWidgets('why they were not read stands in the list, with the way to read them again', (tester) async {
    await _open(tester, [[]]);
    final machine = World.backend.sources;
    machine.failing['CheckoutPullRequests'] = const DaemonRefusal('PlaceUnreadable', {
      'detail': 'the forge did not answer',
    });
    await _sources(tester).pullRequests.read();
    await _press(tester, _field);
    expect(find.text('Not read: the forge did not answer'), findsOneWidget);
    machine.failing.clear();
    machine.openPages[_branch] = [
      [_toMain],
    ];
    await _press(tester, const Key('review-again'));
    expect(find.text('#128 into main'), findsOneWidget);
  });

  Future<void> toTheStart(WidgetTester tester) async {
    await World.toStartStep(tester, StartPage.task);
    await _press(tester, const Key('start-agent'));
    await _press(tester, const ValueKey<String>('start-agent-choice an-agent'));
    await World.toStartStep(tester, StartPage.review);
  }

  // Harm: a review that failed is tried again as ordinary work, which nobody asked for.
  testWidgets('a review that failed is tried again as the same review, or as work once none is picked', (tester) async {
    await _open(tester, [
      [_toRelease, _toMain],
    ]);
    await _pick(tester, 128);
    await toTheStart(tester);
    await _press(tester, const Key('start-go'));
    World.backend.launch.addError(const DaemonRefusal('ForgeCredentialRefused', {'detail': 'the forge refused it'}));
    await World.settle(tester);
    await tester.tap(find.text('Try again').last);
    await World.settle(tester);
    expect(World.starting.reviewing?.number, 128);
    await World.toStartStep(tester, StartPage.review);
    await _press(tester, const Key('start-go'));
    expect(World.backend.reviewsStarted, hasLength(2));
    expect(World.backend.reviewsStarted.last, World.backend.reviewsStarted.first);
    World.backend.launch.addError(const DaemonRefusal('ForgeCredentialRefused', {'detail': 'the forge refused it'}));
    await World.settle(tester);
    await tester.tap(find.text('Try again').last);
    await World.settle(tester);
    await World.toStartStep(tester, StartPage.repository);
    await _press(tester, _field);
    await _press(tester, const Key('review-none'));
    expect(find.text('Guarded'), findsOneWidget);
    expect(World.starting.reviewing, isNull);
  });

  // Harm: another task of the guessed name is shown as the review, and the way to try again is gone.
  testWidgets('a review refused before the machine named it is taken for no other task', (tester) async {
    await _open(tester, [
      [_toMain],
    ]);
    await _pick(tester, 128);
    await toTheStart(tester);
    expect(World.starting.press()!.named, isEmpty);
  });

  // Harm: a review starts though the machine did not answer the last question before it.
  // Harm: the page of a review whose agent is signed in says that it cannot authenticate and that a repository is still to
  // choose, as the machine's check is asked without the checkout, which it does not know.
  testWidgets('a review whose agent can start shows neither a cost nor a repository to choose', (tester) async {
    await _open(tester, [
      [_toMain],
    ]);
    await _pick(tester, 128);
    await World.toStartStep(tester, StartPage.task);
    await _press(tester, const Key('start-agent'));
    await _press(tester, const ValueKey<String>('start-agent-choice an-agent'));
    for (final page in [StartPage.task, StartPage.review]) {
      await World.toStartStep(tester, page);
      expect(find.textContaining('Choose which repository'), findsNothing, reason: '$page');
      expect(find.textContaining('authenticate'), findsNothing, reason: '$page');
      expect(find.textContaining('clear up'), findsNothing, reason: '$page');
    }
  });

  // Harm: an agent without a sign-in reviews nothing, and the page says it in words about work or not at all.
  testWidgets('a review whose agent is not signed in says so, and what that costs', (tester) async {
    await _open(tester, [
      [_toMain],
    ]);
    World.backend.nextReadiness = const Readiness(
      ready: false,
      outcome: StartOutcome('CREDENTIAL_MISSING'),
      agent: 'an-agent',
      provider: 'a-provider',
      credential: 'a-provider',
      detail: '',
      agentSource: 'ONLY_ONE',
    );
    await _pick(tester, 128);
    await World.toStartStep(tester, StartPage.task);
    await _press(tester, const Key('start-agent'));
    await _press(tester, const ValueKey<String>('start-agent-choice an-agent'));
    expect(find.textContaining('holds no credential called a-provider'), findsOneWidget);
    expect(find.textContaining('The agent cannot sign in, so the review would fail'), findsOneWidget);
    expect(find.textContaining('container'), findsNothing);
  });

  testWidgets('a check that failed holds the review', (tester) async {
    await _open(tester, [
      [_toMain],
    ]);
    await _pick(tester, 128);
    await toTheStart(tester);
    World.backend.canStartFails = 'the disk is full';
    await _press(tester, const Key('start-go'));
    expect(World.backend.reviewsStarted, isEmpty);
  });

  // Harm: ordinary work from a checkout waits for the origin, or starts from a branch nobody chose.
  testWidgets("the checkout's own branch is chosen though the origin does not have it", (tester) async {
    await _open(tester, const [[]], atTheOrigin: const <String>['main']);
    expect(World.starting.reviewing, isNull);
    expect(_sources(tester).checkout?.branch, _branch);
    expect(find.textContaining(_branch), findsWidgets);
    await World.toStartStep(tester, StartPage.task);
    expect(World.starting.checkoutBranch, _branch);
    expect(World.backend.askedFrom.last, _branch);
  });

  testWidgets("the checkout's own branch is chosen though the origin could not be read", (tester) async {
    await _open(tester, const [[]], notRead: true);
    await World.toStartStep(tester, StartPage.task);
    expect(World.starting.checkoutBranch, _branch);
    expect(World.backend.askedFrom.last, _branch);
  });

  testWidgets('another branch chosen is the one the machine is asked about and started from', (tester) async {
    await _open(tester, const [[]]);
    _sources(tester).chooseBranch('main');
    await World.settle(tester);
    await startOrdinaryWork(tester);
    expect(World.backend.askedFrom.last, 'main');
    expect(World.backend.startedFrom, ['main']);
  });

  testWidgets('a checkout without an origin offers the pull requests of the forge its settings name', (tester) async {
    await _open(
      tester,
      [
        [_toMain],
      ],
      origin: '',
      central: _origin,
    );
    await _pick(tester, 128);
    expect(World.starting.reviewing?.number, 128);
  });

  testWidgets('a checkout on no branch offers neither field, and work starts from it as before', (tester) async {
    await _open(tester, const [[]], branch: null);
    expect(find.byKey(_field), findsNothing);
    expect(World.backend.sources.asked.where((each) => each.startsWith('CheckoutPullRequests')), isEmpty);
    await World.toStartStep(tester, StartPage.task);
    expect(World.starting.checkoutBranch, isNull);
    expect(World.backend.askedFrom.last, isNull);
  });

  // Harm: a review whose agent has ended still reads as going on, and cannot be picked.
  testWidgets('the same checkout chosen again reads its pull requests again', (tester) async {
    await _open(tester, [
      [OpenPullRequest(128, url: _url(128), target: 'main', reviewedBy: 'review-128', beingReviewed: true)],
    ]);
    World.backend.sources.openPages[_branch] = [
      [OpenPullRequest(128, url: _url(128), target: 'main', reviewedBy: 'review-128')],
    ];
    await World.chooseACheckout(tester, _shop);
    await World.settle(tester);
    await _pick(tester, 128);
    expect(World.starting.reviewing?.number, 128);
  });
}
