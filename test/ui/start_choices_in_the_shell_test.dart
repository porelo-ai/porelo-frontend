import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/ui/start_review_view.dart';
import 'package:porelo_frontend/src/ui/start_work_view.dart';

import '../features/step/i_select_the_project.dart';
import '../features/step/i_start_work_in_default_on.dart';
import '../features/step/i_start_work_in_this_project.dart';
import '../features/step/the_machine_has_the_project_default.dart';
import '../features/step/the_project_has_the_repositories.dart';
import '../features/support/world.dart';

void main() {
  const folder = '/home/me/x';

  Future<void> onACheckoutWithASubtree(WidgetTester tester, {required String addressFrom}) async {
    await World.startBackend(World.work);
    await theMachineHasTheProjectDefault(tester);
    await World.startApp(tester);
    World.backend.sources.putACheckout(folder, branch: 'main', origin: 'https://example.org/acme/x.git');
    World.backend.theFirstStartSays = const FirstStart(outcome: 'NOTHING_RECOGNIZED');
    World.backend.sources.hold(
      folder,
      Subtree(
        directory: 'lib',
        address: 'https://example.org/acme/lib.git',
        addressFrom: addressFrom,
        remote: 'lib',
        branch: 'main',
        split: 'c1',
        squashed: true,
      ),
    );
    World.shell.goTo(Section.work);
    await World.settle(tester);
    await tester.tap(find.byKey(const Key('new-work')));
    await World.settle(tester);
    await World.chooseWhereItRuns(tester, project: defaultProject);
    await World.chooseACheckout(tester, folder);
  }

  // Harm: a start that brings all of its work back into the checkout is held for an address nothing is sent to.
  testWidgets('the subtrees of a checkout are seen and ask for nothing before it is put into Default', (tester) async {
    await onACheckoutWithASubtree(tester, addressFrom: 'remote');
    expect(find.byKey(const ValueKey<String>('subtree lib')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('subtree-keep lib')), findsNothing);
    expect(World.backend.checkoutsEntered, isEmpty);
    final next = find.byKey(const Key('wizard-next'));
    expect(tester.widget<ButtonStyleButton>(next).onPressed, isNotNull, reason: 'nothing is to be confirmed');
    await tester.tap(next);
    await World.settle(tester);
    expect(World.startStepShown(tester), 'The task', reason: 'what was seen is not asked once more');
    expect(World.backend.checkoutsEntered, <String>[folder]);
    expect(World.backend.addedToDefault, isEmpty);
    expect(World.backend.sources.asked.where((each) => each.startsWith('Keep')), isEmpty);
    expect(find.textContaining('approved work goes back into it'), findsOneWidget);
    await World.toStartStep(tester, StartPage.repository);
    await World.toStartStep(tester, StartPage.task);
    expect(World.backend.inDefault, hasLength(1));
    await World.toStartStep(tester, StartPage.review);
    expect(find.text('Approved work'), findsOneWidget);
    expect(find.textContaining('Into the checkout $folder on'), findsOneWidget);
  });

  testWidgets('looking at a checkout with subtrees and leaving keeps nothing', (tester) async {
    await onACheckoutWithASubtree(tester, addressFrom: 'remote');
    await World.leaveTheStart(tester);
    expect(World.backend.addedToDefault, isEmpty);
    expect(World.backend.sources.asked.where((each) => each.startsWith('Keep')), isEmpty);
  });

  // Harm: the prompt of a start is kept on this computer, where nobody looks for it.
  testWidgets('More options offers credentials alone, and the review names no job', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    await theProjectHasTheRepositories(tester, 'checkout', 'checkout, payments-api');
    await iSelectTheProject(tester, 'checkout');
    await iStartWorkInThisProject(tester);
    await World.openMoreOptions(tester);
    expect(find.textContaining('More credentials'), findsWidgets);
    expect(find.textContaining('Keep it to start again'), findsNothing);
    await World.toStartStep(tester, StartPage.review);
    expect(find.textContaining('Keep it to start again'), findsNothing);
  });

  // Harm: a person who started nothing keeps a repository in Default they know nothing of.
  testWidgets('a start that is not sent does not keep the repository', (tester) async {
    await World.startBackend(World.work);
    await theMachineHasTheProjectDefault(tester);
    await World.startApp(tester);
    World.elsewhere.theProjectsItHas = List.of(World.backend.theProjectsItHas);
    const elsewhere = Machine(name: 'elsewhere', socketPath: '/unused');
    await World.machines.add(elsewhere);
    World.shell.goTo(Section.work);
    await World.settle(tester);
    await tester.tap(find.byKey(const Key('new-work')));
    await World.settle(tester);
    await World.chooseWhereItRuns(tester, machine: 'elsewhere', project: defaultProject);
    await iStartWorkInDefaultOn(tester, 'git@example.org:acme/tools.git');
    expect(World.elsewhere.inDefault, hasLength(1));
    await World.toStartStep(tester, StartPage.review);
    World.elsewhere.whileAskedToStart = () => World.machines.forget(elsewhere);
    await tester.tap(find.byKey(const Key('start-go')));
    await World.settle(tester);
    expect(World.elsewhere.starts, isEmpty);
    await World.leaveTheStart(tester);
    expect(World.elsewhere.inDefault, isEmpty);
  });

  /// What the dialog's last step says of what was chosen.
  List<String> reviewed(WidgetTester tester) => [
    for (final said in tester.widgetList<Text>(
      find.descendant(of: find.byType(ReviewedStep), matching: find.byType(Text)),
    ))
      said.data ?? said.textSpan!.toPlainText(),
  ];

  /// Lets time pass until the dialog was told to close and is drawn anew, still on the screen.
  Future<void> untilItFades(WidgetTester tester) async {
    final dialog = find.byType(StartWorkDialog);
    final route = ModalRoute.of(tester.element(dialog))!;
    for (var i = 0; route.isActive; i++) {
      if (i == 200) fail('the dialog does not close');
      await tester.pump(const Duration(milliseconds: 5));
    }
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump(const Duration(milliseconds: 20));
    expect(dialog, findsOneWidget, reason: 'it is still fading');
  }

  for (final (where, choose) in [
    (
      'a project',
      (WidgetTester tester) async {
        await World.startApp(tester);
        await theProjectHasTheRepositories(tester, 'checkout', 'checkout, payments-api');
        await iSelectTheProject(tester, 'checkout');
        await iStartWorkInThisProject(tester);
      },
    ),
    (
      'Default',
      (WidgetTester tester) async {
        await theMachineHasTheProjectDefault(tester);
        await World.startApp(tester);
        World.shell.goTo(Section.work);
        await World.settle(tester);
        await tester.tap(find.byKey(const Key('new-work')));
        await World.settle(tester);
        await World.chooseWhereItRuns(tester, project: defaultProject);
        await iStartWorkInDefaultOn(tester, 'git@example.org:acme/tools.git');
      },
    ),
  ]) {
    // Harm: a person whose work just started reads that no project is selected, and starts it once more.
    testWidgets('the start dialog keeps what was chosen in $where until it is gone', (tester) async {
      await World.startBackend(World.work);
      await choose(tester);
      await World.toStartStep(tester, StartPage.review);
      final chosen = reviewed(tester);
      expect(chosen, containsAll(<String>['Project', 'Repository']));

      await tester.tap(find.byKey(const Key('start-go')));
      await untilItFades(tester);
      expect(reviewed(tester), chosen);
      expect(find.text('No project is selected.'), findsNothing);
      await World.settle(tester);
      expect(World.backend.starts, hasLength(1));
      expect(find.byType(StartWorkDialog), findsNothing);
    });
  }

  testWidgets('the start dialog keeps what was chosen until it is gone after Cancel too', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    await theProjectHasTheRepositories(tester, 'checkout', 'checkout, payments-api');
    await iSelectTheProject(tester, 'checkout');
    await iStartWorkInThisProject(tester);
    await World.toStartStep(tester, StartPage.review);
    final chosen = reviewed(tester);
    await tester.tap(find.byKey(const Key('wizard-leave')));
    await untilItFades(tester);
    expect(reviewed(tester), chosen);
    expect(find.text('No project is selected.'), findsNothing);
    await World.settle(tester);
    expect(World.backend.starts, isEmpty);
  });

  // Harm: as above, where a repository's branches answer only while the dialog closes.
  testWidgets('an answer that comes while the start dialog closes changes nothing in it', (tester) async {
    await World.startBackend(World.work);
    final branches = World.backend.sources.held['RepositoryBranches'] = Completer<void>();
    await World.startApp(tester);
    await theProjectHasTheRepositories(tester, 'checkout', 'checkout, payments-api');
    await iSelectTheProject(tester, 'checkout');
    await iStartWorkInThisProject(tester);
    await World.toStartStep(tester, StartPage.review);
    expect(World.backend.sources.asked.where((each) => each.startsWith('RepositoryBranches')), isNotEmpty);
    final chosen = reviewed(tester);
    await tester.tap(find.byKey(const Key('start-go')));
    await untilItFades(tester);
    branches.complete();
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pump(const Duration(milliseconds: 10));
    expect(reviewed(tester), chosen);
    await World.settle(tester);
    expect(World.backend.starts, hasLength(1));
  });
}
