import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/step/i_choose_from_the_menu_of_the_project.dart';
import '../features/step/i_choose_from_the_menu_of_the_tile.dart';
import '../features/step/i_start_work_in_this_project.dart';
import '../features/support/tiles.dart';
import '../features/support/world.dart';
import '../support/said.dart';

const _notice = RuntimeNotice(
  runtime: 'microsandbox',
  lacks: ['memory_limit', 'process_limit', 'egress_enforced', 'credentials_outside', 'gate', 'security_label'],
  id: 'microsandbox:all',
);
const _stopped = 'porelo-checkout-tests';
final _stoppedTask = Task.from(
  said(contract.Task.fromJson, <String, dynamic>{
    ...wire(World.anAgentsTask('an-agent', 'tests', 'checkout', 'checkout', running: false)),
    'name': _stopped,
    // A run of its own: a task a person works in goes on as it is, and has no notice.
    'mode': 'UNATTENDED',
    'prompt': 'Check the totals',
  }),
);

final _shown = find.byKey(const Key('runtime-notice'));

/// What a weaker runtime does not protect stands on the screen before the press that starts under it.
void main() {
  Future<void> window(WidgetTester tester, double width) async {
    tester.view.physicalSize = Size(width, 800);
    await World.settle(tester);
  }

  Future<void> press(WidgetTester tester, Finder at) async {
    await tester.ensureVisible(at);
    await tester.pump();
    await tester.tap(at);
    await World.settle(tester);
  }

  for (final width in [1280.0, 390.0]) {
    // Harm: a person starts work without having read that it is less protected.
    testWidgets('the form has the notice on the page that starts, $width wide', (tester) async {
      await World.startBackend([]);
      World.backend.runtimeNotice = _notice;
      await World.startApp(tester);
      await window(tester, width);
      World.machines.fleet.selectProject('checkout');
      await iStartWorkInThisProject(tester);
      await World.toStartStep(tester, StartPage.task);
      World.starting.chooseAgent('other-agent');
      await World.settle(tester);
      await tester.enterText(find.byKey(const Key('start-name')), 'totals');
      await World.settle(tester);
      await World.toStartStep(tester, StartPage.review);
      expect(_shown, findsOneWidget);
      expect(find.textContaining('It runs under microsandbox'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await World.pressStart(tester);
      expect(World.backend.runtimeNoticesShown, [_notice.id]);
    });

    // Harm: the one press that asks nothing else starts it unread, or starts it twice.
    testWidgets('Start it again shows the notice first and starts once it is agreed to, $width wide', (tester) async {
      await World.startBackend([_stoppedTask]);
      World.backend.runtimeNotice = _notice;
      final held = World.backend.heldReadiness = Completer<void>();
      await World.startApp(tester);
      await window(tester, width);
      World.shell.goTo(Section.work);
      await World.settle(tester);
      await toTheTile(tester, _stopped);
      final start = find.byKey(const Key('tile-start'));
      await press(tester, start);
      await press(tester, start);
      expect(_shown, findsNothing);
      held.complete();
      World.backend.heldReadiness = null;
      await World.settle(tester);
      expect(_shown, findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(World.backend.starts, isEmpty);
      await press(tester, find.byKey(const Key('start-again-it')));
      expect(World.backend.starts, hasLength(1));
      expect(World.backend.runtimeNoticesShown, [_notice.id]);
      expect(_shown, findsNothing);
    });

    // Harm: a task is removed and made again with less protection before the person could read it.
    testWidgets('Recreate takes no yes until the machine answered, and shows the notice, $width wide', (tester) async {
      await World.startBackend([_stoppedTask]);
      World.backend.runtimeNotice = _notice;
      final held = World.backend.heldReadiness = Completer<void>();
      await World.startApp(tester);
      await window(tester, width);
      World.shell.goTo(Section.work);
      await World.settle(tester);
      await iChooseFromTheMenuOfTheTile(tester, 'Recreate it, so it picks up a newly built environment', _stopped);
      final yes = find.byKey(const Key('recreate-it'));
      expect(tester.widget<ButtonStyleButton>(yes).onPressed, isNull);
      expect(_shown, findsNothing);
      held.complete();
      World.backend.heldReadiness = null;
      await World.settle(tester);
      expect(_shown, findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(World.backend.removals, isEmpty);
      await press(tester, yes);
      expect(World.backend.runtimeNoticesShown, [_notice.id]);
    });
  }

  group('Start agents', () {
    Future<void> open(WidgetTester tester) async {
      await World.startBackend([]);
      World.backend.theProjectsItHas = [
        const Project(
          name: 'checkout',
          securityClass: 'guarded',
          file: '/srv/checkout/project.yml',
          mirror: '/srv/checkout/.porelo/mirror',
          pending: 0,
          tasks: 0,
          running: 0,
          prepared: true,
          preparedState: 'READY',
          repositories: ['ledger', 'docs'],
          repositoryStates: [
            Repository(name: 'ledger', behindReason: 'NEVER_CHECKED', agent: 'an-agent', goesBy: 'Agent ledger'),
            Repository(name: 'docs', behindReason: 'NEVER_CHECKED', agent: 'an-agent', goesBy: 'Agent docs'),
          ],
        ),
      ];
      await World.startApp(tester);
      await World.settle(tester);
    }

    Future<void> choose(WidgetTester tester) =>
        iChooseFromTheMenuOfTheProject(tester, 'Start an agent for each repository…', 'checkout');

    // Harm: several tasks start less protected than the person read.
    testWidgets('has the notice once above the repositories, and not again on the next page', (tester) async {
      await open(tester);
      World.backend.runtimeNotice = _notice;
      await choose(tester);
      expect(_shown, findsOneWidget);
      await press(tester, find.byKey(const Key('wizard-next')));
      expect(_shown, findsNothing);
    });

    // Harm: a person who goes on before the machine answered never sees it, and the start says it was read.
    testWidgets('has the notice on the next page where it came only there', (tester) async {
      await open(tester);
      World.backend.runtimeNotice = _notice;
      final held = World.backend.heldReadiness = Completer<void>();
      await choose(tester);
      expect(_shown, findsNothing);
      await press(tester, find.byKey(const Key('wizard-next')));
      held.complete();
      World.backend.heldReadiness = null;
      await World.settle(tester);
      expect(_shown, findsOneWidget);
    });
  });
}
