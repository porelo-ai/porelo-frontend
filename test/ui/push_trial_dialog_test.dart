import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../features/step/i_ask_to_run_the_tests_of_the_waiting_push.dart';
import '../features/step/i_go_to_the_work.dart';
import '../features/step/i_open_the_waiting_push.dart';
import '../features/step/i_review_what_is_waiting_at_the_gate.dart';
import '../features/step/i_select_the_project.dart';
import '../features/step/i_start_the_trial_typing.dart';
import '../features/support/world.dart';

/// The question to the machine between *Start it* and the start of a trial, in the window itself.
void main() {
  final dialog = find.byKey(const Key('trial-command'));

  Future<void> ask(WidgetTester tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    await iGoToTheWork(tester);
    await iSelectTheProject(tester, 'checkout');
    await iReviewWhatIsWaitingAtTheGate(tester);
    await iOpenTheWaitingPush(tester);
    await iAskToRunTheTestsOfTheWaitingPush(tester);
  }

  // Harm: a start the machine said would fail.
  testWidgets('a refusal keeps the dialog open and starts nothing, and pressing again asks again', (tester) async {
    await ask(tester);
    World.backend.nextReadiness = const Readiness(
      ready: false,
      outcome: StartOutcome.settingsNotAllowed,
      agent: '',
      provider: '',
      credential: '',
      detail: '',
    );
    await iStartTheTrialTyping(tester, 'make test');
    expect(find.byKey(const Key('trial-held')), findsOneWidget);
    expect(tester.widget<TextField>(dialog).controller!.text, 'make\ntest');
    expect(World.terminals, isEmpty);

    World.backend.nextReadiness = null;
    await tester.tap(find.byKey(const Key('trial-start')));
    await World.settle(tester);
    expect(World.backend.askedTrials, hasLength(2));
    expect(World.terminals.single.command.join(' '), contains('--no-agent'));
  });

  // Harm: a container the person decided against, or the page below closed.
  testWidgets('left while the machine is asked, a late yes starts nothing and closes nothing else', (tester) async {
    await ask(tester);
    final held = World.backend.heldReadiness = Completer<void>();
    await iStartTheTrialTyping(tester, 'make test');
    expect(World.backend.askedTrials, hasLength(1));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(dialog, findsOneWidget, reason: 'it is still fading out');
    expect(World.backend.checksEnded, 1, reason: 'the question is ended at the machine');
    held.complete();
    await World.settle(tester);
    expect(dialog, findsNothing);
    expect(find.byKey(const Key('review-try')), findsOneWidget);
    expect(World.terminals, isEmpty);
  });

  // Harm: a decision on a review that is out of date.
  testWidgets('a push that moved starts nothing, and its review is read again', (tester) async {
    await ask(tester);
    World.backend.readinessFails = const DaemonRefusal('PlaceUnreadable', <String, dynamic>{
      'reason': 'MovedSinceReview',
    });
    await iStartTheTrialTyping(tester, 'make test');
    expect(dialog, findsNothing);
    expect(World.terminals, isEmpty);
    expect(World.backend.reviewedIn, hasLength(2));
  });
}
