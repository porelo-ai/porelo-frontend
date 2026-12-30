import 'dart:async';
import 'dart:io' show Socket;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/viewer_systems.dart';

import '../features/support/explanations.dart';
import '../features/support/world.dart';

/// A computer with a viewer that runs and is never connected.
class _Asked extends LinuxViewer implements ViewDoor, RunningViewer {
  _Asked(this.asked) : super(environment: const {});

  final void Function() asked;
  final _over = Completer<void>();

  @override
  String get address => 'x';

  @override
  Stream<Socket> get arrivals => const Stream.empty();

  @override
  bool isOf(Socket socket, int? pid) => false;

  @override
  Future<void> close() async {}

  @override
  Future<RunningViewer> startViewer(String path, List<String> arguments) async => this;

  @override
  int get pid => 1;

  @override
  Future<void> get ended => _over.future;

  @override
  Future<String> get lastWords async => '';

  @override
  Future<void> stop() async {
    if (!_over.isCompleted) _over.complete();
  }

  @override
  String? find() => '/viewer';

  @override
  Future<ViewDoor> open() async {
    asked();
    return this;
  }
}

Future<void> _open(WidgetTester tester) async {
  await World.startBackend(World.work);
  await World.startApp(tester);
  World.shell.goTo(Section.work);
  await World.settle(tester);
  await closeTheExplanations(tester);
  await World.settle(tester);
}

Future<void> _menu(WidgetTester tester, String task) async {
  final menu = find.byKey(ValueKey<String>('tile-menu $task'));
  await tester.ensureVisible(menu);
  await tester.tap(menu);
  await World.settle(tester);
}

void main() {
  const view = ValueKey<String>('work.view');

  // Harm: a view is offered where there is none, or closes another task's.
  testWidgets('a task with a view offers it, says that it is open, and closes that one', (tester) async {
    await _open(tester);
    final [mine, other, ...] = [
      for (final each in World.work)
        if (each.running) each.name,
    ];
    await _menu(tester, mine);
    expect(find.byKey(view), findsNothing);
    await tester.tapAt(const Offset(5, 715));
    await World.settle(tester);

    World.backend.viewIs(mine, open: false);
    await World.settle(tester);
    var asked = 0;
    World.viewerSystem = () => _Asked(() => asked++);
    await _menu(tester, mine);
    await tester.tap(find.byKey(view));
    await World.settle(tester);
    expect(asked, 1);
    expect(World.views.holds(World.machines.current, mine), isTrue);
    expect(World.views.holds(World.machines.current, other), isFalse);
    expect(find.byKey(const Key('tile-view-open')), findsNothing, reason: 'the machine did not say so yet');

    // Pressed again before the machine says that it is open, it opens no second one.
    await _menu(tester, mine);
    await tester.tap(find.byKey(view), warnIfMissed: false);
    await World.settle(tester);
    expect(asked, 1);
    await tester.tapAt(const Offset(5, 715));
    await World.settle(tester);

    World.backend.viewIs(mine, open: true);
    await World.settle(tester);
    expect(find.byKey(const Key('tile-view-open')), findsOneWidget);
    await tester.tap(find.byKey(const Key('tile-view-close')));
    await World.settle(tester);
    expect(World.backend.closedViews, [mine]);
    expect(World.views.holds(World.machines.current, mine), isFalse, reason: 'its viewer went with it');
    expect(find.byKey(const Key('tile-view-open')), findsNothing);
    await tester.pump(const Duration(seconds: 31));
  });

  // Harm: the person presses View and nothing happens, or the window installs a program by itself.
  testWidgets('without the viewer View starts nothing and names the command', (tester) async {
    await _open(tester);
    final task = World.work.firstWhere((each) => each.running).name;
    World.backend.viewIs(task, open: false);
    await World.settle(tester);
    await _menu(tester, task);
    await tester.tap(find.byKey(view));
    await World.settle(tester);
    expect(find.text('sudo apt install tigervnc-viewer'), findsOneWidget);
    expect(World.views.holds(World.machines.current, task), isFalse);
    await tester.tap(find.byKey(const Key('viewer-close')));
    await World.settle(tester);
    expect(find.byKey(const Key('viewer-close')), findsNothing);
  });

  group('on the page of its console', () {
    const open = Key('running-view');
    const close = Key('running-view-close');

    Future<String> toTheConsole(WidgetTester tester, {bool? view}) async {
      await _open(tester);
      await tester.tap(find.byKey(const Key('work-view-running')));
      await World.settle(tester);
      final task = tester.widget<Text>(find.byKey(const Key('running-name'))).data!;
      if (view != null) World.backend.viewIs(task, open: view);
      await World.settle(tester);
      return task;
    }

    bool pressable(WidgetTester tester) => tester.widget<TextButton>(find.byKey(open)).onPressed != null;

    // Harm: as in the list, a view is offered where there is none, a second viewer starts, or another task's is closed.
    testWidgets('one button opens the view of the task shown and closes it', (tester) async {
      final task = await toTheConsole(tester);
      expect(find.byKey(open), findsNothing);
      expect(find.byKey(close), findsNothing);

      World.backend.viewIs(task, open: false);
      await World.settle(tester);
      var asked = 0;
      World.viewerSystem = () => _Asked(() => asked++);
      final place = tester.getTopLeft(find.byKey(open));
      final console = tester.getTopLeft(find.byKey(const Key('running-protection')));
      await tester.tap(find.byKey(open));
      await World.settle(tester);
      expect(asked, 1);
      expect(World.views.holds(World.machines.current, task), isTrue);
      expect(pressable(tester), isFalse, reason: 'its viewer starts, and the machine did not say yet that it is open');
      await tester.tap(find.byKey(open), warnIfMissed: false);
      await World.settle(tester);
      expect(asked, 1);

      World.backend.viewIs(task, open: true);
      await World.settle(tester);
      expect(find.byKey(open), findsNothing);
      expect(tester.getTopLeft(find.byKey(close)), place);
      expect(tester.getTopLeft(find.byKey(const Key('running-protection'))), console);
      await tester.tap(find.byKey(close));
      await World.settle(tester);
      expect(World.backend.closedViews, [task]);
      expect(World.views.holds(World.machines.current, task), isFalse, reason: 'its viewer went with it');
      expect(find.byKey(close), findsNothing);
      expect(pressable(tester), isTrue);
      await tester.pump(const Duration(seconds: 31));
    });

    // Harm: the button offers to open what is open already, or to close what is gone.
    testWidgets('the button follows a view opened and closed elsewhere', (tester) async {
      final task = await toTheConsole(tester, view: false);
      expect(pressable(tester), isTrue);
      World.backend.viewIs(task, open: true);
      await World.settle(tester);
      expect(find.byKey(open), findsNothing);
      expect(find.byKey(close), findsOneWidget);
      World.backend.viewIs(task, open: false);
      await World.settle(tester);
      expect(find.byKey(close), findsNothing);
      expect(pressable(tester), isTrue);
    });

    // Harm: the viewer is closed before the machine ever said that it was open, and View stays gray.
    testWidgets('View can be pressed again once its viewer ended by itself', (tester) async {
      final task = await toTheConsole(tester, view: false);
      final viewer = _Asked(() {});
      World.viewerSystem = () => viewer;
      await tester.tap(find.byKey(open));
      await World.settle(tester);
      expect(pressable(tester), isFalse);
      await viewer.stop();
      await World.settle(tester);
      expect(World.views.holds(World.machines.current, task), isFalse);
      if (find.byKey(const Key('viewer-close')).evaluate().isNotEmpty) {
        await tester.tap(find.byKey(const Key('viewer-close')));
        await World.settle(tester);
      }
      expect(pressable(tester), isTrue);
      await tester.pump(const Duration(seconds: 31));
    });
  });
}
