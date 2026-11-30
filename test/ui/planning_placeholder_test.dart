import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/planner.dart';
import 'package:porelo_frontend/src/app/planner_service.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/ui/planning_embedding.dart';
import 'package:porelo_planning/planning_fake.dart' show mockStartTask;
import 'package:porelo_planning/porelo_planning.dart';

import '../features/support/world.dart';

void main() {
  /// Every start a planner of these tests was asked for: none may be, on Linux.
  final starts = <String>[];

  // Recorded rather than failed in the start itself, whose failure the window takes for a start refused.
  tearDown(() {
    final seen = [...starts];
    starts.clear();
    expect(seen, isEmpty, reason: 'no planner may be started on Linux');
  });
  // Harm: a window that reaches no planner shows an empty board, or a board of its own, as if it planned.
  testWidgets('a window without planning says where planning comes from and shows no board', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester, planningServed: false);

    World.shell.goTo(Section.planning);
    await World.settle(tester);

    expect(find.text(planningNotReached), findsOneWidget);
    expect(find.byType(PlanningScreen), findsNothing);
    expect(find.byKey(const ValueKey('rail planning')), findsOneWidget, reason: 'the rail keeps the place');
    expect(find.byKey(const Key('rail-open-work-count')), findsNothing, reason: 'nothing is counted without a planner');
  });

  // Harm: the planning a window was given is hidden behind the line for a window without one.
  testWidgets('a window given planning shows its board and not the line', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);

    World.shell.goTo(Section.planning);
    await World.settle(tester);

    expect(find.byType(PlanningScreen), findsOneWidget);
    expect(find.text(planningNotReached), findsNothing);
  });

  // Harm: a window whose computer has no planner shows an empty board as if planning had nothing, or counts nothing as 0.
  testWidgets('a window whose planner is not installed says so in the planning place and shows no board', (
    tester,
  ) async {
    final runtime = Directory.systemTemp.createTempSync('planner-runtime-');
    Process.runSync('chmod', ['700', runtime.path]);
    addTearDown(() => runtime.deleteSync(recursive: true));
    late LocalPlanner planner;
    await World.startBackend(World.work);
    await World.startApp(
      tester,
      planning: (machines) => plannerPlanning(
        planner = LocalPlanner.of(
          machines,
          runtimeDirectory: runtime.path,
          start: (executable, _) async {
            starts.add(executable);
            throw ProcessException(executable, const [], 'the test starts none');
          },
          // The account's planner service as systemctl shows one that is not installed; nothing else is run.
          service: PlannerService(
            osRelease: () async => null,
            run: (program, arguments, {inDirectory, environment = const {}, input}) async => program == 'systemctl'
                ? (code: 0, out: 'LoadState=not-found\nActiveState=inactive\nUnitFileState=\n', err: '')
                : throw ProcessException(program, arguments, 'the test runs no $program'),
          ),
        ),
        machines,
      ),
    );
    addTearDown(planner.dispose);
    World.shell.goTo(Section.planning);
    await World.settle(tester);
    expect(find.text(plannerLookedFor), findsOneWidget, reason: 'the place says it looks before it knows');

    await tester.runAsync(planner.reach);
    await World.settle(tester);

    expect(find.text(plannerNotInstalled), findsOneWidget);
    expect(find.byType(PlanningScreen), findsNothing);
    expect(find.byKey(const Key('rail-open-work-count')), findsNothing, reason: 'nothing is counted without a planner');
  }, skip: Platform.isWindows); // Linux only: porelo-planner, its runtime directory and POSIX modes.

  // Harm: a planner the window reached stays hidden behind the line, so its boards are never shown.
  testWidgets('a window that reaches its planner shows the planning screen in place of the line', (tester) async {
    final runtime = Directory.systemTemp.createTempSync('planner-runtime-');
    Process.runSync('chmod', ['700', runtime.path]);
    addTearDown(() => runtime.deleteSync(recursive: true));
    final directory = Directory('${runtime.path}/porelo-planner')..createSync();
    Process.runSync('chmod', ['700', directory.path]);
    // A port something listens on: an address file naming one nothing listens on is a planner gone, taken away.
    final listening = await tester.runAsync(() => ServerSocket.bind(InternetAddress.loopbackIPv4, 0));
    addTearDown(() => listening!.close());
    final address = File('${directory.path}/planner.json')
      ..writeAsStringSync(jsonEncode({'port': listening!.port, 'token': 't'}));
    Process.runSync('chmod', ['600', address.path]);
    final planner = LocalPlanner(
      projects: () => const [],
      repositories: (project) => throw StateError('no project is read'),
      runtimeDirectory: runtime.path,
      candidates: const [],
    );
    addTearDown(planner.dispose);
    await World.startBackend(World.work);
    await World.startApp(tester, planning: (machines) => plannerPlanning(planner, machines));
    World.shell.goTo(Section.planning);

    await tester.runAsync(planner.reach);
    await World.settle(tester);

    expect(find.byType(PlanningScreen), findsOneWidget);
    expect(find.byKey(const Key('planning-not-reached')), findsNothing);
  }, skip: Platform.isWindows); // Linux only: porelo-planner, its runtime directory and POSIX modes.

  // Harm: an offer the planner makes with no press opens the start's progress over what the person does, or is never
  // started.
  testWidgets('an offer nobody pressed is started as one the window only lists', (tester) async {
    final runtime = Directory.systemTemp.createTempSync('planning-offered');
    addTearDown(() => runtime.deleteSync(recursive: true));
    final planner = LocalPlanner(
      projects: () => const [],
      repositories: (project) => throw StateError('no project is read'),
      runtimeDirectory: runtime.path,
      candidates: const [],
    );
    addTearDown(planner.dispose);
    late EmbeddedPlanning embedded;
    await World.startBackend(World.work);
    await World.startApp(tester, planning: (machines) => embedded = plannerPlanning(planner, machines));

    expect(embedded.startOffered, embedded.starts!.call);
    expect(embedded.startTask, embedded.starts!.pressed);
  }, skip: Platform.isWindows); // Linux only: porelo-planner's runtime directory and POSIX modes.

  // Harm: a planner that was not reached at the start stays unreached until the window is restarted.
  testWidgets('refreshing tries a planner not yet reached again', (tester) async {
    final planner = _Unreached();
    addTearDown(planner.dispose);
    await World.startBackend(World.work);
    await World.startApp(tester, planning: (_) => EmbeddedPlanning(planner, startTask: mockStartTask));
    World.shell.goTo(Section.planning);
    await World.settle(tester);
    expect(find.text(plannerNotInstalled), findsOneWidget);

    await World.tapInView(tester, 'refresh-all');
    await World.settle(tester);

    expect(planner.reaches, 1);
  });

  // Harm: on Windows a person whose planner does not run has no way from the planning place to start it.
  testWidgets('a planner the person may start is offered with one button that starts it', (tester) async {
    final planner = _Unreached(offered: true);
    addTearDown(planner.dispose);
    await World.startBackend(World.work);
    await World.startApp(tester, planning: (_) => EmbeddedPlanning(planner, startTask: mockStartTask));

    World.shell.goTo(Section.planning);
    await World.settle(tester);

    expect(find.byKey(const Key('planning-start-planner')), findsOneWidget);
    await tester.tap(find.byKey(const Key('planning-start-planner')));
    await World.settle(tester);

    expect(planner.started, 1);
  });

  // Harm: a button that starts nothing stands beside a planner that cannot be started.
  testWidgets('a planner not offered for a start shows no button', (tester) async {
    final planner = _Unreached();
    addTearDown(planner.dispose);
    await World.startBackend(World.work);
    await World.startApp(tester, planning: (_) => EmbeddedPlanning(planner, startTask: mockStartTask));

    World.shell.goTo(Section.planning);
    await World.settle(tester);

    expect(find.byKey(const Key('planning-start-planner')), findsNothing);
  });
}

/// A planner the window has not reached, which counts how often it is asked to try again.
class _Unreached extends ChangeNotifier implements PlanningClient, PlanningReach, StartsWhenAsked {
  _Unreached({this.offered = false});

  final bool offered;
  int reaches = 0;
  int started = 0;

  @override
  bool get startOffered => offered;

  @override
  Future<void> startNow() async => started++;

  @override
  String? get notReached => plannerNotInstalled;

  @override
  Future<void> reach() async => reaches++;

  @override
  List<PlanningProvider> get providers => const [];

  @override
  String? get currentProvider => null;

  @override
  String? get chosenProject => null;

  @override
  Future<void> taskEvent(
    String project,
    String task,
    PlanningTaskEvent event, {
    required String offer,
    required String container,
    required String machine,
    PlanningTaskEnded? ended,
    List<PlanningLanding> landed = const [],
    PlanningStartRefusal? refusal,
  }) async {}
}
