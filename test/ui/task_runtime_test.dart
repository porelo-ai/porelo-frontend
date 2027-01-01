import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/work_held.dart';
import 'package:porelo_frontend/src/ui/panes.dart';

import '../support/said.dart';

const _row = Key('task-runtime');

Future<void> _detail(WidgetTester tester, Map<String, dynamic> parts) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final held = WorkHeld();
  addTearDown(held.dispose);
  final task = Task.from(
    said(contract.Task.fromJson, <String, dynamic>{
      'name': 'porelo-checkout-screener-1',
      'state': 'Up 4 min',
      ...parts,
    }),
  );
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: WorkDetail(task: task, held: held, onClose: () {}, machine: 'build'),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

String _words(WidgetTester tester) =>
    tester.widget<SelectableText>(find.descendant(of: find.byKey(_row), matching: find.byType(SelectableText))).data!;

/// What a task's details say of the runtime its container runs under, and of the protections it is without.
void main() {
  // Harm: a person believes a task is held to a limit, or confined, where its runtime does neither.
  testWidgets('a gVisor task names its runtime and each protection it lacks in a sentence', (tester) async {
    await _detail(tester, {
      'runtime': 'gvisor',
      'lacks': ['processor_limit', 'security_label'],
    });
    expect(
      _words(tester),
      'gVisor\n'
      'A task has no processor limit.\n'
      "The machine's SELinux or AppArmor does not confine this task.",
    );
    expect(find.text('Runtime says'), findsOneWidget, reason: "the container's state stays what it was");
    expect(find.text('Up 4 min'), findsOneWidget);
  });

  testWidgets('one that lacks nothing names the runtime alone', (tester) async {
    await _detail(tester, {'runtime': 'gvisor', 'lacks': <String>[]});
    expect(_words(tester), 'gVisor');
  });

  // Harm: a task of which nothing is known reads as one that lacks no protection.
  testWidgets('one whose machine did not say what it lacks says that', (tester) async {
    await _detail(tester, {'runtime': 'gvisor'});
    expect(_words(tester), 'gVisor\nprotections it lacks: not said');
  });

  // Harm: a later runtime or protection is dropped, or its text forges a line of its own.
  testWidgets('a runtime and a word this window does not know stand there as given, each on one line', (tester) async {
    await _detail(tester, {
      'runtime': 'later\nstandard',
      'lacks': ['moat', 'two\nlines', ''],
    });
    expect(_words(tester), 'later\\nstandard\nmoat\ntwo\\nlines\na protection the machine did not name');
  });

  // Harm: a task whose runtime was never recorded reads as one that runs as always.
  testWidgets('one whose machine recorded no runtime says that it is not known', (tester) async {
    await _detail(tester, {'weaker': true});
    expect(_words(tester), 'not known');
  });

  // Harm: every task that runs as always is suddenly told to lack something.
  testWidgets('a standard task has no such row', (tester) async {
    await _detail(tester, {
      'runtime': 'standard',
      'lacks': ['security_label'],
      'weaker': false,
    });
    expect(find.text('porelo-checkout-screener-1'), findsWidgets, reason: 'its page is there');
    expect(find.byKey(_row), findsNothing);
    expect(find.text('Container runtime'), findsNothing);
    expect(find.textContaining('SELinux'), findsNothing);
  });
}
