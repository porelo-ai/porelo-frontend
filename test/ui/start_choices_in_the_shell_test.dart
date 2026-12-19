import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/ui/shell/start_form_view.dart';

import '../features/step/i_select_the_project.dart';
import '../features/step/i_start_work_in_default_on.dart';
import '../features/step/i_start_work_in_this_project.dart';
import '../features/step/the_machine_has_the_project_default.dart';
import '../features/step/the_project_has_the_repositories.dart';
import '../features/support/world.dart';

void main() {
  const folder = '/home/me/x';

  Future<void> onACheckoutWithASubtree(WidgetTester tester, {required String addressFrom}) async {
    final picker = pickACheckout;
    addTearDown(() => pickACheckout = picker);
    pickACheckout = ({initialDirectory, title}) async => folder;
    await World.startBackend(World.work);
    await theMachineHasTheProjectDefault(tester);
    await World.startApp(tester);
    World.clonesHere[folder] = 'https://example.org/acme/x.git';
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
    await World.tapInView(tester, 'default-checkout');
  }

  // Harm: work goes back to an address nobody confirmed, or looking at a checkout leaves its repository in Default.
  testWidgets('the subtrees of a checkout here are seen and confirmed before anything is put into Default', (
    tester,
  ) async {
    await onACheckoutWithASubtree(tester, addressFrom: 'remote');
    expect(find.byKey(const ValueKey<String>('subtree lib')), findsOneWidget);
    final next = find.byKey(const Key('wizard-next'));
    expect(tester.widget<ButtonStyleButton>(next).onPressed, isNull, reason: 'its address is only suggested');
    await World.tapInView(tester, 'subtree-keep lib');
    expect(
      World.backend.sources.asked,
      contains('KeepSubtreeSource $folder lib https://example.org/acme/lib.git main'),
    );
    expect(World.backend.addedToDefault, isEmpty);
    await tester.tap(next);
    await World.settle(tester);
    expect(World.startStepShown(tester), 'The task', reason: 'what was seen and confirmed is not asked once more');
    expect(World.backend.addressesTakenFrom, <(String, String)>[('https://example.org/acme/x.git', folder)]);
    // Back, where an address may be confirmed anew, and on again: the machine is told of it once more.
    await World.toStartStep(tester, StartPage.repository);
    await World.toStartStep(tester, StartPage.task);
    expect(World.backend.addressesTakenFrom, hasLength(2));
    expect(World.backend.inDefault, hasLength(1));
  });

  testWidgets('looking at a checkout with subtrees and leaving keeps nothing', (tester) async {
    await onACheckoutWithASubtree(tester, addressFrom: 'remote');
    await World.leaveTheStart(tester);
    expect(World.backend.addedToDefault, isEmpty);
    expect(World.backend.sources.asked.where((each) => each.startsWith('Keep')), isEmpty);
  });

  // Harm: the person asked for a job and finds none, or one nobody named stands among the jobs.
  testWidgets('a job asked for is kept with the start, and holds it while it has no name', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    await theProjectHasTheRepositories(tester, 'checkout', 'checkout, payments-api');
    await iSelectTheProject(tester, 'checkout');
    await iStartWorkInThisProject(tester);
    await World.openMoreOptions(tester);
    await World.tapInView(tester, 'template-wanted');
    final next = find.byKey(const Key('wizard-next'));
    expect(tester.widget<ButtonStyleButton>(next).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('template-name')), 'nightly');
    await World.settle(tester);
    await World.pressStart(tester);
    expect(World.backend.starts, hasLength(1));
    expect([for (final each in World.templates.all) each.name], <String>['nightly']);
  });

  Future<void> toTheReviewWithAJob(WidgetTester tester) async {
    await World.openMoreOptions(tester);
    await World.tapInView(tester, 'template-wanted');
    await tester.enterText(find.byKey(const Key('template-name')), 'nightly');
    await World.settle(tester);
    await World.toStartStep(tester, StartPage.review);
  }

  // Harm: a person who started nothing keeps a job and a repository in Default they know nothing of.
  testWidgets('a start that is not sent keeps neither the job nor the repository', (tester) async {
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
    await toTheReviewWithAJob(tester);
    World.elsewhere.whileAskedToStart = () => World.machines.forget(elsewhere);
    await tester.tap(find.byKey(const Key('start-go')));
    await World.settle(tester);
    expect(World.elsewhere.starts, isEmpty);
    await World.leaveTheStart(tester);
    expect(World.templates.all, isEmpty);
    expect(World.elsewhere.inDefault, isEmpty);
  });

  // Harm: the person counts on a job that is gone once the window closes.
  testWidgets('a job that could not be saved is said, and the start goes on', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    await theProjectHasTheRepositories(tester, 'checkout', 'checkout, payments-api');
    await iSelectTheProject(tester, 'checkout');
    await iStartWorkInThisProject(tester);
    await toTheReviewWithAJob(tester);
    World.settingsRefuse = 'No space left on device';
    await tester.tap(find.byKey(const Key('start-go')));
    await World.settle(tester);
    expect(World.backend.starts, hasLength(1));
    expect(find.textContaining('No space left on device'), findsWidgets);
  });
}
