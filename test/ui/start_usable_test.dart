import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/step/i_start_work_in_default_on.dart';
import '../features/step/the_machine_has_the_project_default.dart';
import '../features/support/world.dart';
import '../support/sent_semantics.dart';

void main() {
  Future<void> openTheStart(WidgetTester tester) async {
    await World.startBackend(World.work);
    await theMachineHasTheProjectDefault(tester);
    await World.startApp(tester);
    World.shell.goTo(Section.work);
    await World.settle(tester);
    await tester.tap(find.byKey(const Key('new-work')));
    await World.settle(tester);
    await World.chooseWhereItRuns(tester, project: defaultProject);
  }

  bool drawnUsable(WidgetTester tester, String key) =>
      tester.widget<ButtonStyleButton>(find.byKey(Key(key))).onPressed != null;

  // Harm: a person with a screen reader, or a test tool, presses a gray button and believes the work started, or passes
  // over a choice that is there.
  testWidgets('each page of the start says of its controls whether they can be used', (tester) async {
    await openTheStart(tester);
    void look(String page) => expect(tester.wronglyUsable, isEmpty, reason: page);

    look('the repositories, none chosen');
    expect(drawnUsable(tester, 'wizard-next'), isFalse);
    expect(tester.sentAsUsable('Next: the task'), isFalse);
    expect(tester.sentAsUsable('From my forges'), isTrue);

    final asked = World.backend.heldReadiness = Completer<void>();
    await iStartWorkInDefaultOn(tester, 'git@example.org:acme/tools.git');
    expect(World.startStepShown(tester), 'The task');
    look('the task, while the machine is asked');
    for (final (key, words) in [('wizard-next', 'More options'), ('wizard-to-review', 'Check and start')]) {
      expect(drawnUsable(tester, key), isFalse, reason: words);
      expect(tester.sentAsUsable(words), isFalse, reason: words);
    }

    asked.complete();
    World.backend.heldReadiness = null;
    await World.settle(tester);
    look('the task, once the machine answered');
    expect(tester.sentAsUsable('The machine chooses'), isTrue, reason: 'the list of agents');
    expect(
      tester.sentAsUsable('You work with An Agent in its console'),
      isTrue,
      reason: 'the list of ways to take part',
    );
    for (final (key, words) in [('wizard-next', 'More options'), ('wizard-to-review', 'Check and start')]) {
      expect(drawnUsable(tester, key), isTrue, reason: words);
      expect(tester.sentAsUsable(words), isTrue, reason: words);
    }

    await World.openMoreOptions(tester);
    look('more options');
    await World.toStartStep(tester, StartPage.review);
    look('the review');
    await World.toStartStep(tester, StartPage.where);
    look('where it runs');
  });
}
