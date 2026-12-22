import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';

import '../features/support/tiles.dart';
import '../features/support/world.dart';
import '../support/said.dart' as answers;

/// What a task a planner ordered says on its row: what it works on, and a build line only where it can have one.
void main() {
  const work = 'porelo-checkout-shell';

  /// The work's rows as a person reads them all: each unfolded, so a build line stands where it is said.
  Future<void> onTheWork(WidgetTester tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
  }

  Future<void> unfolded(WidgetTester tester) async {
    await toThePlace(tester, 'work');
    for (final row in workRows().evaluate().toList()) {
      final it = find.byWidget(row.widget);
      final fold = find.descendant(
        of: it,
        matching: find.byWidgetPredicate((widget) => '${widget.key}'.startsWith("[<'tile-fold ")),
      );
      if (fold.evaluate().isEmpty) continue;
      if (find.descendant(of: it, matching: find.byKey(const Key('tile-details'))).evaluate().isNotEmpty) continue;
      await tester.ensureVisible(fold.first);
      await tester.tap(fold.first);
      await tester.pump();
    }
    await World.settle(tester);
  }

  Finder said(String words) => find.descendant(of: workRows(), matching: find.text(words));

  /// The key [work] was started by, as the planner's running work names it and the machine lists it.
  const callerKey = '00000000-0000-4000-8000-000000000589';

  /// The window as it stands once the planner started [work] for its order of [role] over [issues] of ST366, now in
  /// [state], and the machine lists it with [rights] and reads its builds but has seen none.
  Future<void> plannedAs(
    WidgetTester tester, {
    required List<String> rights,
    String state = 'Implementing',
    List<String> issues = const ['PI68'],
    String role = 'author',
  }) async {
    await World.startBackend(World.work);
    // The planner's running work, read where the planner plans the project, names the task by its key.
    World.planning.projectWork['checkout'] = {
      'runs': [
        {
          'story': 'ST366',
          'run': '00000000-0000-4000-9000-0000000000cd',
          'since': '2026-01-01T14:00:00Z',
          'tasks': [
            {
              'key': callerKey,
              'task': 'pi',
              'issues': issues,
              'role': role,
              'state': state,
              'since': '2026-01-01T14:00:00Z',
              'atWork': true,
            },
          ],
          'keysWanted': 0,
        },
      ],
      'needsYou': <Object>[],
    };
    final listed = World.backend.tasksNow.firstWhere((task) => task.name == work);
    // The machine lists the task with the key the planner started it by, from its first list on.
    World.backend.bringsUp(
      Task.from(
        answers.said(contract.Task.fromJson, {
          ...wire(listed),
          'callerKey': callerKey,
          'rights': rights,
          'workspace': rights.contains('push') ? 'own' : 'readOnly',
        }),
      ),
    );
    World.backend.followBuilds(work, builds: const <Build>[], reader: 'github');
    await World.startApp(tester);
    await World.settle(tester);
    // The planner's running work is read once the first row asks for it, and the rows are drawn again when it came.
    await toThePlace(tester, 'work');
    await World.settle(tester);
    await unfolded(tester);
  }

  // Harm: a person reads an analysis as a build that has not run, or cannot tell which issue a task is for.
  testWidgets('an analysis says its issue, story and stage, and no build line before it pushed', (tester) async {
    await plannedAs(tester, role: 'analyst', rights: const ['report'], state: 'In analysis');

    expect(said('PI68 of ST366, In analysis'), findsOneWidget);
    expect(said('No build yet'), findsNothing);
  });

  testWidgets('an estimate says its issues, story and stage, and no build line before it pushed', (tester) async {
    await plannedAs(tester, role: 'estimator', rights: const ['report'], state: 'Estimating', issues: ['PI68', 'PI69']);
    expect(said('PI68, PI69 of ST366, Estimating'), findsOneWidget);
    expect(said('No build yet'), findsNothing);
  });

  testWidgets('a reader says its stage, and no build line before it pushed', (tester) async {
    await plannedAs(tester, role: 'reviewer', rights: const ['reply', 'openThreads'], state: 'Reading');
    expect(said('PI68 of ST366, Reading'), findsOneWidget);
    expect(said('No build yet'), findsNothing);
  });

  // Harm: work that may push loses the line that says its build has not run.
  testWidgets('work that may push says its issues, story and state, and its build line', (tester) async {
    await plannedAs(tester, rights: const ['push', 'reply']);

    expect(said('PI68 of ST366, Implementing'), findsOneWidget);
    expect(said('No build yet'), findsOneWidget);
  });

  /// The fact of the gate on the work's own row.
  Finder gateFact() =>
      find.descendant(of: tileFor(work), matching: find.byKey(const ValueKey<String>('tile-fact gate')));

  // Harm: a task with no gate and nothing to push is said to have commits at a gate, or a build that has not run.
  testWidgets('a task the machine lists without the right to push says nothing of a gate or a build', (tester) async {
    await onTheWork(tester);
    final listed = World.backend.tasksNow.firstWhere((task) => task.name == work);
    World.backend.bringsUp(
      Task.from(answers.said(contract.Task.fromJson, {...wire(listed), 'workspace': 'readOnly', 'rights': <String>[]})),
    );
    World.backend.followBuilds(work, builds: const <Build>[], reader: 'github');
    await World.settle(tester);
    await unfolded(tester);

    expect(said('No build yet'), findsNothing);
    expect(gateFact(), findsNothing);
    expect(find.descendant(of: tileFor(work), matching: find.text('Commits at the gate')), findsNothing);
  });

  // Harm: a planned stage that may not push is said to have commits at a gate.
  testWidgets('a planned stage that may not push says nothing of a gate', (tester) async {
    await plannedAs(tester, role: 'analyst', rights: const ['report'], state: 'In analysis');

    expect(gateFact(), findsNothing);
    expect(said('No build yet'), findsNothing);
  });

  // Harm: work that may push loses the fact of its gate.
  testWidgets('work that may push says its gate as before', (tester) async {
    await plannedAs(tester, rights: const ['push', 'reply']);

    expect(gateFact(), findsOneWidget);
    expect(said('No build yet'), findsOneWidget);
  });

  // Harm: work no planner ordered, or one an earlier build kept, gains a line it cannot fill, or loses its build line.
  testWidgets('work no planner ordered here says nothing more, and its build line as before', (tester) async {
    await onTheWork(tester);
    final listed = World.backend.tasksNow.firstWhere((task) => task.name == work);
    World.backend.bringsUp(
      Task.from(
        answers.said(contract.Task.fromJson, {
          ...wire(listed),
          'rights': ['push'],
        }),
      ),
    );
    World.backend.followBuilds(work, builds: const <Build>[], reader: 'github');
    await World.settle(tester);
    await unfolded(tester);

    expect(find.byKey(const Key('tile-works-on')), findsNothing);
    expect(said('No build yet'), findsOneWidget);
  });
}
