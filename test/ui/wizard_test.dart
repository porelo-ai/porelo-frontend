import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/ui/start_review_view.dart';
import 'package:porelo_frontend/src/ui/tokens.dart';
import 'package:porelo_frontend/src/ui/wizard.dart';

import '../features/support/world.dart';
import '../support/real_letters.dart';

void main() {
  late TextEditingController first;
  late TextEditingController second;
  late ValueNotifier<WizardActionState> action;
  late int starts;

  setUp(() {
    first = TextEditingController();
    second = TextEditingController();
    action = ValueNotifier(WizardActionState.waiting);
    starts = 0;
  });
  tearDown(() {
    first.dispose();
    second.dispose();
    action.dispose();
  });

  Future<void> tap(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(Key(key)));
    await World.settle(tester);
  }

  Future<void> open(WidgetTester tester, {bool goesOn = false}) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => Wizard(
                  title: 'An example',
                  action: 'Start the example',
                  changes: Listenable.merge([first, second, action]),
                  steps: [
                    WizardStep(
                      title: 'First',
                      words: 'Give the first value.',
                      panel: (_) => TextField(key: const Key('first'), controller: first),
                      check: () => first.text.isEmpty ? 'Give a first value before going on.' : null,
                      summary: () => [first.text],
                    ),
                    WizardStep(
                      title: 'Second',
                      words: 'Give the second value.',
                      panel: (_) => TextField(key: const Key('second'), controller: second),
                      check: () => second.text.isEmpty ? 'Give a second value before going on.' : null,
                      summary: () => [second.text],
                    ),
                  ],
                  actionSteps: [
                    WizardActionStep(
                      title: 'Working',
                      words: 'Wait for the answer.',
                      panel: (_) => Text('External answer: ${action.value.name}'),
                      run: () async {
                        starts++;
                        action.value = WizardActionState.running;
                      },
                      state: () => action.value,
                      goesOnWhenLeft: () => goesOn && action.value == WizardActionState.running,
                    ),
                  ],
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await World.settle(tester);
  }

  // Harm: a change made for a block's wizard moves the window's own wizards away from the look people know.
  testWidgets("the window's own wizard keeps its step line, its review words and its way out", (tester) async {
    await open(tester);
    expect(find.text('Step 1 of 4 — First'), findsOneWidget);
    expect(find.text('Leave'), findsOneWidget);
    expect(find.byType(StepMarks), findsNothing);
    expect(
      tester.getSize(find.descendant(of: find.byType(AlertDialog), matching: find.byType(Material)).first).width,
      608,
      reason: 'the 560 body of a dialog that explains',
    );
    await tester.enterText(find.byKey(const Key('first')), 'one');
    await tester.pump();
    await tap(tester, 'wizard-next');
    await tester.enterText(find.byKey(const Key('second')), 'two');
    await tester.pump();
    await tap(tester, 'wizard-next');
    expect(find.text('Step 3 of 4 — Check and start'), findsOneWidget);
    expect(find.text('Check every answer before starting.'), findsOneWidget);
    expect(find.byType(ReviewedStep), findsNothing);
  });

  // Harm: incomplete answers can reach an external action that costs money or writes data.
  testWidgets('next refuses an incomplete step and names the reason', (tester) async {
    await open(tester);
    expect(tester.widget<ButtonStyleButton>(find.byKey(const Key('wizard-next'))).onPressed, isNull);
    expect(find.text('Give a first value before going on.'), findsOneWidget);
    await tap(tester, 'wizard-next');
    expect(find.byKey(const Key('first')), findsOneWidget);
    expect(starts, 0);
    await tester.enterText(find.byKey(const Key('first')), 'one');
    await tester.pump();
    await tap(tester, 'wizard-next');
    expect(find.byKey(const Key('second')), findsOneWidget);
    expect(tester.widget<ButtonStyleButton>(find.byKey(const Key('wizard-next'))).onPressed, isNull);
    expect(starts, 0);
  });

  // Harm: a repeated click on Next starts work before the review and explicit start decision.
  testWidgets('a stale next button cannot accept the start decision', (tester) async {
    await open(tester);
    await tester.enterText(find.byKey(const Key('first')), 'one');
    await tester.pump();
    await tap(tester, 'wizard-next');
    await tester.enterText(find.byKey(const Key('second')), 'two');
    await tester.pump();
    final next = tester.widget<ButtonStyleButton>(find.byKey(const Key('wizard-next'))).onPressed!;
    next();
    next();
    await World.settle(tester);
    expect(starts, 0, reason: 'the review must have its own start decision');
    expect(find.byKey(const Key('wizard-start')), findsOneWidget);
  });

  // Harm: navigating back loses answers that the person already supplied.
  testWidgets('back keeps both steps values', (tester) async {
    await open(tester);
    await tester.enterText(find.byKey(const Key('first')), 'one');
    await tester.pump();
    await tap(tester, 'wizard-next');
    await tester.enterText(find.byKey(const Key('second')), 'two');
    await tester.pump();
    await tap(tester, 'wizard-back');
    expect(tester.widget<TextField>(find.byKey(const Key('first'))).controller!.text, 'one');
    await tap(tester, 'wizard-next');
    expect(tester.widget<TextField>(find.byKey(const Key('second'))).controller!.text, 'two');
  });

  // Harm: leaving silently discards answers that took work to provide.
  testWidgets('leave asks before dropping supplied values', (tester) async {
    await open(tester);
    await tester.enterText(find.byKey(const Key('first')), 'keep this');
    await tester.pump();
    await tap(tester, 'wizard-leave');
    expect(find.byKey(const Key('wizard-confirm leave')), findsOneWidget);
    expect(find.byType(Wizard), findsOneWidget);
    await tap(tester, 'wizard-stay');
    expect(tester.widget<TextField>(find.byKey(const Key('first'))).controller!.text, 'keep this');
    await tap(tester, 'wizard-leave');
    await tap(tester, 'wizard-confirm leave');
    expect(find.byType(Wizard), findsNothing);
  });

  // Harm: retaining a refusal after correction leaves external work stuck on stale answers.
  testWidgets('returning from a refused action runs it again after correcting an answer', (tester) async {
    await open(tester);
    await tester.enterText(find.byKey(const Key('first')), 'one');
    await tester.pump();
    await tap(tester, 'wizard-next');
    await tester.enterText(find.byKey(const Key('second')), 'two');
    await tester.pump();
    await tap(tester, 'wizard-next');
    await tap(tester, 'wizard-start');
    expect(starts, 1);
    action.value = WizardActionState.refused;
    await tester.pump();
    expect(find.text('External answer: refused'), findsOneWidget);
    await tap(tester, 'wizard-back');
    await tap(tester, 'wizard-back');
    await tester.enterText(find.byKey(const Key('second')), 'corrected');
    await tester.pump();
    await tap(tester, 'wizard-next');
    expect(find.text('corrected'), findsOneWidget, reason: 'the start decision must review the new answer');
    await tap(tester, 'wizard-start');
    expect(starts, 2);
    expect(second.text, 'corrected');
    expect(find.text('External answer: refused'), findsNothing);
    expect(find.text('External answer: running'), findsOneWidget);
  });

  Future<void> startTheAction(WidgetTester tester) async {
    await tester.enterText(find.byKey(const Key('first')), 'one');
    await tester.pump();
    await tap(tester, 'wizard-next');
    await tester.enterText(find.byKey(const Key('second')), 'two');
    await tester.pump();
    await tap(tester, 'wizard-next');
    expect(starts, 0);
    await tap(tester, 'wizard-start');
    expect(starts, 1);
  }

  // Harm: a running external action is forgotten while it can still rent or change a machine.
  testWidgets('a running action asks before leave and cannot finish early', (tester) async {
    await open(tester);
    await startTheAction(tester);
    expect(tester.widget<ButtonStyleButton>(find.byKey(const Key('wizard-next'))).onPressed, isNull);
    await tap(tester, 'wizard-leave');
    expect(find.byKey(const Key('wizard-confirm leave')), findsOneWidget);
    expect(find.text('External answer: running'), findsOneWidget);
    await tap(tester, 'wizard-stay');
    action.value = WizardActionState.waiting;
    await tester.pump();
    expect(tester.widget<ButtonStyleButton>(find.byKey(const Key('wizard-next'))).onPressed, isNull);
    action.value = WizardActionState.refused;
    await tester.pump();
    expect(tester.widget<ButtonStyleButton>(find.byKey(const Key('wizard-next'))).onPressed, isNull);
    action.value = WizardActionState.done;
    await tester.pump();
    await tap(tester, 'wizard-next');
    expect(find.byType(Wizard), findsNothing);
  });

  // Harm: Back beside a running action offers a way that means nothing there and races the work, which goes on.
  testWidgets('a running action offers no Back, and Back comes again once it has answered', (tester) async {
    await open(tester);
    await startTheAction(tester);
    expect(find.byKey(const Key('wizard-back')), findsNothing);
    expect(find.byKey(const Key('wizard-leave')), findsOneWidget);
    action.value = WizardActionState.waiting;
    await tester.pump();
    await tap(tester, 'wizard-back');
    await tap(tester, 'wizard-confirm back');
    expect(find.byKey(const Key('wizard-start')), findsOneWidget);
    await tap(tester, 'wizard-start');
    expect(starts, 1, reason: 'returning to an action still under way must not start it twice');
    action.value = WizardActionState.refused;
    await tester.pump();
    expect(
      find.byKey(const Key('wizard-back')),
      findsOneWidget,
      reason: 'a refused action is corrected on a step before',
    );
  });

  // Harm: a person is warned about the very way the work is meant to go on, and stays to watch a run of minutes.
  testWidgets('an action that goes on by design leaves without asking', (tester) async {
    await open(tester, goesOn: true);
    await startTheAction(tester);
    await tap(tester, 'wizard-leave');
    expect(find.byKey(const Key('wizard-confirm leave')), findsNothing);
    expect(find.byType(Wizard), findsNothing);
  });

  // Harm: an action marked to go on that was refused goes on nowhere, and Leave drops every answer without asking.
  testWidgets('an action that would go on asks before leave once it was refused', (tester) async {
    await open(tester, goesOn: true);
    await startTheAction(tester);
    action.value = WizardActionState.refused;
    await tester.pump();
    await tap(tester, 'wizard-leave');
    expect(find.byKey(const Key('wizard-confirm leave')), findsOneWidget);
  });

  // Harm: a wrong answer seen in the review can be corrected only by stepping back through every later step.
  testWidgets('the review offers Change beside each step, and Next goes back to the review', (tester) async {
    await open(tester);
    await tester.enterText(find.byKey(const Key('first')), 'one');
    await tester.pump();
    await tap(tester, 'wizard-next');
    await tester.enterText(find.byKey(const Key('second')), 'two');
    await tester.pump();
    await tap(tester, 'wizard-next');
    expect(find.byKey(const Key('wizard-change 0')), findsOneWidget);
    expect(find.byKey(const Key('wizard-change 1')), findsOneWidget);
    await tap(tester, 'wizard-change 0');
    expect(find.byKey(const Key('first')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('first')), 'uno');
    await tester.pump();
    await tap(tester, 'wizard-next');
    expect(
      find.byKey(const Key('wizard-start')),
      findsOneWidget,
      reason: 'Next after a Change goes back to the review',
    );
    expect(find.text('uno'), findsOneWidget);
    expect(find.text('two'), findsOneWidget);
    expect(starts, 0);
  });

  // Harm: a Change that skips the review's own checks lets an emptied answer reach the start.
  testWidgets('an answer emptied through Change holds Next on its step', (tester) async {
    await open(tester);
    await tester.enterText(find.byKey(const Key('first')), 'one');
    await tester.pump();
    await tap(tester, 'wizard-next');
    await tester.enterText(find.byKey(const Key('second')), 'two');
    await tester.pump();
    await tap(tester, 'wizard-next');
    await tap(tester, 'wizard-change 1');
    await tester.enterText(find.byKey(const Key('second')), '');
    await tester.pump();
    expect(tester.widget<ButtonStyleButton>(find.byKey(const Key('wizard-next'))).onPressed, isNull);
    expect(find.text('Give a second value before going on.'), findsOneWidget);
  });

  Future<bool?> openStarting(
    WidgetTester tester, {
    required Future<bool> Function() start,
    bool Function()? firstShown,
    bool Function()? canLeave,
  }) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    bool? answered;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => answered = await showDialog<bool>(
                context: context,
                builder: (_) => Wizard(
                  title: 'A start',
                  action: 'Start',
                  changes: Listenable.merge([first, second]),
                  start: start,
                  canLeave: canLeave,
                  steps: [
                    WizardStep(
                      title: 'First',
                      words: 'Give the first value.',
                      panel: (_) => TextField(key: const Key('first'), controller: first),
                      check: () => null,
                      summary: () => ['first: ${first.text}'],
                      shown: firstShown,
                    ),
                    WizardStep(
                      title: 'Second',
                      words: 'Give the second value.',
                      panel: (_) => TextField(key: const Key('second'), controller: second),
                      check: () => second.text.isEmpty ? 'Give a second value before going on.' : null,
                      summary: () => ['second: ${second.text}'],
                    ),
                  ],
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await World.settle(tester);
    return answered;
  }

  // Harm: a question with nothing to choose stands in the way, or its answer is missing from the review.
  testWidgets('a step not shown is passed over, and its answer stays in the review', (tester) async {
    first.text = 'given';
    await openStarting(tester, start: () async => true, firstShown: () => false);
    expect(find.byKey(const Key('second')), findsOneWidget);
    expect(find.byKey(const Key('wizard-back')), findsNothing);
    await tester.enterText(find.byKey(const Key('second')), 'two');
    await tester.pump();
    await tap(tester, 'wizard-next');
    expect(find.text('first: given'), findsOneWidget);
    expect(find.byKey(const Key('wizard-change 0')), findsNothing);
    expect(find.byKey(const Key('wizard-change 1')), findsOneWidget);
    await tap(tester, 'wizard-back');
    expect(find.byKey(const Key('second')), findsOneWidget);
  });

  // Harm: a refused start closes the wizard and drops what the person chose.
  testWidgets('the start closes the wizard with true once it answers true, and stays when refused', (tester) async {
    var answer = false;
    var asked = 0;
    await openStarting(
      tester,
      start: () async {
        asked++;
        return answer;
      },
    );
    await tap(tester, 'wizard-next');
    await tester.enterText(find.byKey(const Key('second')), 'two');
    await tester.pump();
    await tap(tester, 'wizard-next');
    await tap(tester, 'wizard-start');
    expect(asked, 1);
    expect(find.text('A start'), findsOneWidget, reason: 'a refused start keeps the wizard');
    answer = true;
    await tap(tester, 'wizard-start');
    expect(asked, 2);
    expect(find.text('A start'), findsNothing);
  });

  // Harm: leaving while the caller cannot let go drops a start under way.
  testWidgets('Leave is offered only while the caller allows it', (tester) async {
    var may = false;
    await openStarting(tester, start: () async => true, canLeave: () => may);
    expect(find.byKey(const Key('wizard-leave')), findsNothing);
    may = true;
    await tester.enterText(find.byKey(const Key('first')), 'x');
    await tester.pump();
    expect(find.byKey(const Key('wizard-leave')), findsOneWidget);
  });

  // Harm: a start that fails says nothing, or Leave while it runs drops the start's answer.
  testWidgets('a start that fails says so and may be pressed again, and Leave waits while it runs', (tester) async {
    Completer<bool>? running;
    var fails = true;
    await openStarting(
      tester,
      start: () async {
        if (fails) throw Exception('the planner went away');
        running = Completer<bool>();
        return running!.future;
      },
    );
    await tap(tester, 'wizard-next');
    await tester.enterText(find.byKey(const Key('second')), 'two');
    await tester.pump();
    await tap(tester, 'wizard-next');
    await tap(tester, 'wizard-start');
    expect(find.textContaining('the planner went away'), findsOneWidget, reason: 'the failure is said');
    expect(tester.widget<FilledButton>(find.byKey(const Key('wizard-start'))).onPressed, isNotNull);

    fails = false;
    await tester.tap(find.byKey(const Key('wizard-start')));
    await tester.pump();
    expect(find.textContaining('the planner went away'), findsNothing);
    expect(find.byKey(const Key('wizard-leave')), findsNothing, reason: 'no leaving while the start runs');
    running!.complete(true);
    await World.settle(tester);
    expect(find.text('A start'), findsNothing);
  });

  // Harm: a mark in the head goes past an answer that does not hold, or past the outside check *Next* waits for, and
  // the work starts on it.
  testWidgets('a mark leads forward only where every answer before it holds, and is asked as Next asks', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var accepts = false;
    var asked = 0;
    WizardStep step(String title, TextEditingController value, {bool last = false}) => WizardStep(
      title: title,
      words: '',
      panel: (_) => TextField(key: Key('field $title'), controller: value),
      check: () => value.text == 'bad' ? '$title does not hold.' : null,
      beforeNext: title == 'One'
          ? () async {
              asked++;
              return accepts;
            }
          : null,
      mayBeLast: last,
      summary: () => const <String>[],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Wizard(
          title: 'An example',
          action: 'Start',
          marksSteps: true,
          changes: Listenable.merge([first, second]),
          steps: <WizardStep>[
            step('One', first),
            step('Two', TextEditingController(), last: true),
            step('Three', second),
          ],
          start: () async => false,
        ),
      ),
    );
    await World.settle(tester);
    bool on(int number) => find.byKey(ValueKey<String>('wizard-at $number')).evaluate().isNotEmpty;
    Future<void> mark(int number) async {
      await tester.tap(find.byKey(ValueKey<String>('wizard-step $number')));
      await World.settle(tester);
    }

    await mark(3);
    expect(on(1), isTrue, reason: 'the outside check refused');
    expect(asked, 1);
    accepts = true;
    first.text = 'bad';
    await tester.pump();
    await mark(3);
    expect(on(1), isTrue, reason: 'the answer shown does not hold');
    expect(asked, 1);
    first.text = 'good';
    second.text = 'bad';
    await tester.pump();
    await mark(4);
    expect(on(1), isTrue, reason: 'a later answer does not hold either');
    await mark(2);
    expect(on(2), isTrue);
    final review = find.byKey(const Key('wizard-to-review'));
    expect(tester.widget<ButtonStyleButton>(review).onPressed, isNull, reason: 'the step passed over does not hold');
    expect(find.text('Three does not hold.'), findsOneWidget);
    second.text = 'good';
    await tester.pump();
    await tester.tap(review);
    await World.settle(tester);
    expect(on(4), isTrue);
    await mark(1);
    expect(on(1), isTrue);
    expect(first.text, 'good');
    final toTheEnd = find.byKey(const ValueKey<String>('wizard-step 4'));
    Focus.of(tester.element(find.descendant(of: toTheEnd, matching: find.text('Check and start')))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await World.settle(tester);
    expect(on(4), isTrue, reason: 'the keyboard presses it as well');
  });

  // Harm: a person in a long wizard who does not see what is still asked of them, or which step a mark leads to.
  testWidgets('every one of eight steps stands named under its mark, whichever is shown', (tester) async {
    await tester.runAsync(loadRealLetters);
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const titles = <String>[
      'Where',
      'The machine',
      'Its use',
      'What it gets',
      'Its login',
      'Check and start',
      'Install',
      'Forge token',
    ];
    final pressed = <int>[];
    for (var at = 0; at < titles.length; at++) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: Sizes.startWizard,
                child: StepMarks(
                  titles: titles,
                  at: at,
                  onPressed: (index) =>
                      () => pressed.add(index),
                ),
              ),
            ),
          ),
        ),
      );
      for (final (index, title) in titles.indexed) {
        final mark = tester.getRect(find.byKey(ValueKey<String>('wizard-step ${index + 1}')));
        final name = tester.getRect(find.text(title));
        expect(mark.contains(name.center), isTrue, reason: '$title under its own mark at step ${at + 1}');
        expect(name.height, lessThan(Sizes.wizardMark), reason: '$title on one line at step ${at + 1}');
      }
    }
    await tester.tap(find.text('Its use'));
    expect(pressed, <int>[2]);
  });

  // Harm: in a narrow window the person cannot read which step they are on, or the marks run out of the dialog.
  testWidgets('where a name does not fit at its mark, the shown step stands whole under the row', (tester) async {
    await tester.runAsync(loadRealLetters);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const five = <String>['Where', 'The repositories', 'The task', 'More options', 'Check and start'];
    const eight = <String>[
      'Where',
      'The machine',
      'Its use',
      'What it gets',
      'Its login',
      'Check and start',
      'Install',
      'Forge token',
    ];
    final short = <String>[for (var at = 0; at < 9; at++) 'S$at'];
    final many = <String>[for (var at = 0; at < 14; at++) 'Step $at'];
    for (final titles in <List<String>>[five, eight, short, many]) {
      for (final scale in <double>[1, 2]) {
        for (var at = 0; at < titles.length; at++) {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: MediaQuery.withClampedTextScaling(
                  minScaleFactor: scale,
                  maxScaleFactor: scale,
                  child: Center(
                    child: SizedBox(
                      width: 310,
                      child: StepMarks(titles: titles, at: at, onPressed: (_) => null),
                    ),
                  ),
                ),
              ),
            ),
          );
          final where = '${titles[at]} of ${titles.length} at text $scale';
          expect(tester.takeException(), isNull, reason: where);
          expect(
            find.byKey(ValueKey<String>('wizard-step ${titles.length}')).hitTestable(),
            findsOneWidget,
            reason: 'the last mark: $where',
          );
          final name = find.text(titles[at]);
          expect(name, findsOneWidget, reason: where);
          final drawn = tester.renderObject<RenderParagraph>(
            find.descendant(of: name, matching: find.byType(RichText)),
          );
          expect(drawn.size.width, greaterThanOrEqualTo(drawn.getMinIntrinsicWidth(double.infinity)), reason: where);
          if (drawn.maxLines == 1 || drawn.overflow == TextOverflow.ellipsis) {
            expect(drawn.size.width, greaterThanOrEqualTo(drawn.getMaxIntrinsicWidth(double.infinity)), reason: where);
          }
        }
      }
    }
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 310,
              child: StepMarks(titles: five, at: 4, onPressed: (_) => null),
            ),
          ),
        ),
      ),
    );
    expect(
      tester.getTopLeft(find.text('Check and start')).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(find.byKey(const ValueKey<String>('wizard-step 5'))).dy),
    );
    expect(
      tester.getSemantics(find.byKey(const ValueKey<String>('wizard-at 5'))).label.split('\n'),
      isNot(contains('Check and start')),
      reason: 'a screen reader has heard the name with the number already',
    );
  });
}
