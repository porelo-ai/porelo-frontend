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
  Future<_Service> opened(WidgetTester tester, _Service service) async {
    addTearDown(service.dispose);
    await World.startBackend(World.work);
    await World.startApp(tester, planning: (_) => EmbeddedPlanning(service, startTask: mockStartTask));
    World.shell.goTo(Section.planning);
    await World.settle(tester);
    return service;
  }

  // Harm: the service started for good, the account lingering and a vault left open while nobody is signed in,
  // without the person having been told so before.
  testWidgets('a stopped service is started only after a confirmation that says what stays open', (tester) async {
    final service = await opened(tester, _Service(const PlannerServiceStopped(), plannerServiceStopped));

    expect(find.text(plannerServiceStopped), findsOneWidget);
    await tester.tap(find.byKey(const Key('planning-start-service')));
    await World.settle(tester);

    final words = tester.widget<Text>(find.byKey(const Key('planning-service-words'))).data!;
    expect(
      words,
      allOf([
        contains('linger'),
        contains('every sign-in'),
        contains('--for'),
        contains('porelo vault lock'),
        contains('while nobody is signed in'),
        contains('systemctl --user disable --now porelo-planner'),
        contains('loginctl disable-linger'),
      ]),
    );

    await tester.tap(find.byKey(const Key('planning-service-no')));
    await World.settle(tester);
    expect(service.starts, 0, reason: 'no answer starts nothing');

    await tester.tap(find.byKey(const Key('planning-start-service')));
    await World.settle(tester);
    await tester.tap(find.byKey(const Key('planning-service-yes')));
    await World.settle(tester);
    expect(service.starts, 1);
  });

  // Harm: a confirmation answered after the service was started meanwhile, from this place or outside it, enables and
  // starts the unit once more.
  testWidgets('a confirmation given once the service no longer stands stopped starts nothing', (tester) async {
    final service = await opened(tester, _Service(const PlannerServiceStopped(), plannerServiceStopped));
    await tester.tap(find.byKey(const Key('planning-start-service')));
    await World.settle(tester);

    service.stands(const PlannerServiceRunning(mainPid: 7));
    await tester.tap(find.byKey(const Key('planning-service-yes')));
    await World.settle(tester);

    expect(service.starts, 0);
  });

  // Harm: a person who started the service outside the window, or whose start failed, has no way to look again but a
  // restart of the window.
  testWidgets('a stopped service offers to look again beside its start', (tester) async {
    await opened(tester, _Service(const PlannerServiceStopped(), plannerServiceStopped));

    expect(find.byKey(const Key('planning-start-service')), findsOneWidget);
    expect(find.byKey(const Key('planning-look-again')), findsOneWidget);
  });

  // Harm: an install run on the person's behalf, or with the wrong package manager.
  testWidgets('a missing service opens a terminal with the install line typed in and not run', (tester) async {
    await opened(
      tester,
      _Service(const PlannerServiceMissing(), plannerNotInstalled, installLine: 'sudo apt install porelo-planner'),
    );
    World.terminals.clear();

    expect(find.text(plannerNotInstalled), findsOneWidget);
    await tester.tap(find.byKey(const Key('planning-install-planner')));
    await World.settle(tester);

    final terminal = World.terminals.single;
    expect(terminal.command.single, startsWith('/'), reason: 'the person\'s shell, by its absolute path');
    expect(terminal.typed, isEmpty, reason: 'nothing typed before the shell printed its prompt');
    terminal.prints('\$ ');
    await World.settle(tester);
    terminal.prints('\$ ');
    await World.settle(tester);
    expect(terminal.typed, ['sudo apt install porelo-planner'], reason: 'typed once, without a line end');
  });

  // Harm: a planner installed from the window's terminal stays unseen until the person thinks of looking again.
  testWidgets('the planner is looked for again once the install terminal is closed', (tester) async {
    final service = await opened(
      tester,
      _Service(const PlannerServiceMissing(), plannerNotInstalled, installLine: 'sudo apt install porelo-planner'),
    );
    await tester.tap(find.byKey(const Key('planning-install-planner')));
    await World.settle(tester);
    expect(service.reaches, 0);

    World.terminals.last.endsWith(0);
    await World.settle(tester);
    await tester.tap(find.byKey(const Key('unlock-done')));
    await World.settle(tester);

    expect(service.reaches, 1);
  });

  testWidgets('a missing service on a distribution the package is not built for offers no terminal', (tester) async {
    await opened(tester, _Service(const PlannerServiceMissing(), plannerNotInstalled));

    expect(find.text(plannerNotInstalled), findsOneWidget);
    expect(find.byKey(const Key('planning-install-planner')), findsNothing);
    expect(find.byKey(const Key('planning-look-again')), findsOneWidget, reason: 'installed by hand, it is found');
  });

  // Harm: an answer systemctl gave that is none of the three known is taken for one of them.
  testWidgets('an unclear service answer is said, with no start and no install offered', (tester) async {
    await opened(tester, _Service(const PlannerServiceUnclear('masked'), 'porelo-planner cannot be reached: masked'));

    expect(find.byKey(const Key('planning-start-service')), findsNothing);
    expect(find.byKey(const Key('planning-install-planner')), findsNothing);
    expect(find.byKey(const Key('planning-look-again')), findsOneWidget);
  });

  // Harm: an upgraded package that never reaches the planner that runs, or a restart offered with no reason.
  testWidgets('an older planner than the package is offered a restart above the board, which restarts it', (
    tester,
  ) async {
    final service = await opened(
      tester,
      _Service(
        const PlannerServiceRunning(mainPid: 7),
        null,
        restart: (running: '0.4.0~snapshot.9', installed: '0.4.0~snapshot.12'),
      ),
    );

    expect(find.textContaining('0.4.0~snapshot.9'), findsOneWidget);
    expect(find.textContaining('0.4.0~snapshot.12'), findsOneWidget);
    await tester.tap(find.byKey(const Key('planning-restart-service')));
    await World.settle(tester);
    expect(service.restarts, 1);
  });

  // Harm: a restart that did not bring the installed build is offered again and again, each one in vain.
  testWidgets('a restart that left the same build answering is said, and not offered again', (tester) async {
    await opened(
      tester,
      _Service(
        const PlannerServiceRunning(mainPid: 7),
        null,
        restart: (running: '0.4.0~snapshot.9', installed: '0.4.0~snapshot.12'),
        unchanged: true,
      ),
    );

    expect(find.byKey(const Key('planning-restart-offer')), findsOneWidget);
    expect(find.textContaining('did not change'), findsOneWidget);
    expect(find.byKey(const Key('planning-restart-service')), findsNothing);
  });

  testWidgets('a planner of the installed build is offered no restart', (tester) async {
    await opened(tester, _Service(const PlannerServiceRunning(mainPid: 7), null));
    expect(find.byKey(const Key('planning-restart-offer')), findsNothing);
  });
}

/// A planner whose user service stands as [serviceState], saying [notReached], counting the starts and restarts asked.
class _Service extends ChangeNotifier implements PlanningClient, PlanningReach, OffersThePlannerService {
  _Service(this.serviceState, this.notReached, {this.installLine, this.restart, this.unchanged = false});

  @override
  PlannerServiceState serviceState;

  /// Stands as [state] from now on, as the service read anew says.
  void stands(PlannerServiceState state) {
    serviceState = state;
    notifyListeners();
  }

  @override
  final String? notReached;

  @override
  final String? installLine;

  final ({String running, String installed})? restart;

  final bool unchanged;

  int starts = 0;
  int restarts = 0;
  int reaches = 0;

  @override
  bool get restartUnchanged => unchanged;

  @override
  ({String running, String installed})? get restartOffered => restart;

  @override
  bool get serviceBusy => false;

  @override
  Future<String?> startService() async {
    starts++;
    return null;
  }

  @override
  Future<String?> restartService() async {
    restarts++;
    return null;
  }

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
