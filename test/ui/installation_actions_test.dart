import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/installation.dart';
import 'package:porelo_frontend/src/app/installation_commands.dart';
import 'package:porelo_frontend/src/app/installation_run.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/ui/installation_page.dart';

import '../support/entry_process.dart';

const _wsl = Machine(name: 'Ubuntu', socketPath: '', kind: 'wsl', distribution: 'Ubuntu');

Future<({List<InstallationAction> asked, MachineInstallation installation})> _page(
  WidgetTester tester, {
  required Installation said,
}) async {
  tester.view
    ..physicalSize = const Size(1280, 800)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final installation = MachineInstallation()..said = said;
  addTearDown(installation.dispose);
  final asked = <InstallationAction>[];
  final filter = TextEditingController();
  addTearDown(filter.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ListenableBuilder(
          listenable: installation,
          builder: (context, _) => InstallationPage(
            machine: _wsl,
            installation: installation,
            head: (
              id: 'machine-section test',
              path: const [],
              pathKey: const Key('path'),
              notices: const [],
              stale: false,
              filter: filter,
            ),
            onReadAgain: () {},
            run: installation.run,
            onAct: asked.add,
            onGo: (_) {},
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return (asked: asked, installation: installation);
}

const _local = Installation(
  kind: InstallationKind.local,
  features: <Feature>[
    Feature(name: 'matrix', state: FeatureState.installed),
    Feature(name: 'forge', state: FeatureState.absent),
    Feature(name: 'kvm', state: FeatureState.absent),
    Feature(name: 'vm-pool', state: FeatureState.absent),
    Feature(name: 'filter', state: FeatureState.installed),
  ],
);

void main() {
  // Harm: the message filter is taken out without the person reading why that is unsafe.
  testWidgets('taking out the filter warns first, and keeping it asks nothing', (tester) async {
    final it = await _page(tester, said: _local);
    await tester.tap(find.byKey(const ValueKey<String>('feature-act filter')));
    await tester.pump();
    expect(find.byKey(const Key('filter-removal-warning')), findsOneWidget);
    expect(find.text(filterRemovalWarning), findsOneWidget);
    await tester.tap(find.byKey(const Key('filter-keep')));
    await tester.pump();
    expect(it.asked, isEmpty);
    await tester.tap(find.byKey(const ValueKey<String>('feature-act filter')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('filter-take-out')));
    await tester.pump();
    final asked = it.asked.single as RemoveFeature;
    expect(asked.arguments, ['remove', 'filter', '--unsafe-confirmed']);
  });

  testWidgets('each feature offers the change its state allows, and the step back to minimal', (tester) async {
    final it = await _page(tester, said: _local);
    expect(tester.widget<TextButton>(find.byKey(const ValueKey<String>('feature-act matrix'))).child, isA<Text>());
    expect(
      find.descendant(of: find.byKey(const ValueKey<String>('feature-act forge')), matching: find.text('Install')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byKey(const ValueKey<String>('feature-act matrix')), matching: find.text('Take out')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('installation-step')));
    await tester.pump();
    expect(it.asked.single, isA<MinimalInstallation>());
  });

  // Harm: a second change is started while one runs, and the two step on each other.
  testWidgets('while a change is planned or runs, no other change is offered', (tester) async {
    final it = await _page(tester, said: _local);
    final run = it.installation.runOr(
      () => InstallationRun(
        EntryWay.to(_wsl)!,
        start: (command) async {
          final entry = EntryProcess(command);
          scheduleMicrotask(
            () => entry
              ..line({
                'state': 'plan',
                'steps': [
                  {'task': 'forge', 'text': 'Installing the forge', 'seconds': 120},
                ],
              })
              ..end(0),
          );
          return entry;
        },
      ),
    );
    await tester.runAsync(() => run.plan(const InstallFeature('forge')));
    await tester.pump();
    expect(
      find.text('• Installing the forge (2 minutes)'),
      findsOneWidget,
      reason: 'the plan shows before anything runs',
    );
    expect(tester.widget<TextButton>(find.byKey(const ValueKey<String>('feature-act forge'))).onPressed, isNull);
    expect(tester.widget<FilledButton>(find.byKey(const Key('installation-step'))).onPressed, isNull);
    expect(find.byKey(const Key('installation-go')), findsOneWidget, reason: 'the planned change waits for its yes');
    expect(find.text('It runs as root in the distribution.'), findsOneWidget);

    // Harm: a plan the person does not want holds every other change of the machine.
    await tester.tap(find.byKey(const Key('installation-not-now')));
    await tester.pump();
    expect(find.byKey(const Key('installation-go')), findsNothing);
    expect(tester.widget<TextButton>(find.byKey(const ValueKey<String>('feature-act forge'))).onPressed, isNotNull);
  });

  // Harm: the person never learns what the run chose on its own, such as which version it installed.
  testWidgets('what a run notes is shown with its result', (tester) async {
    final it = await _page(tester, said: _local);
    final run = it.installation.runOr(
      () => InstallationRun(
        EntryWay.to(_wsl)!,
        start: (command) async {
          final entry = EntryProcess(command);
          scheduleMicrotask(
            () => entry
              ..line({'state': 'note', 'msg': 'Took the newest porelo-planner of the snapshots channel.'})
              ..line({'state': 'end', 'run': '20261213T101731Z-f553c3d6', 'exit': 0})
              ..end(0),
          );
          return entry;
        },
      ),
    );
    await tester.runAsync(() => run.follow('20261213T101731Z-f553c3d6'));
    await tester.pump();
    expect(find.byKey(const Key('installation-run-done')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('installation-run-note-0'))).data,
      'Took the newest porelo-planner of the snapshots channel.',
    );
  });

  // Harm: a WSL distribution can never take the step to the full installation, whose login it reads itself.
  testWidgets('a minimal WSL distribution offers the step to the full installation', (tester) async {
    final it = await _page(
      tester,
      said: const Installation(
        kind: InstallationKind.minimal,
        features: <Feature>[
          Feature(name: 'matrix', state: FeatureState.absent),
          Feature(name: 'forge', state: FeatureState.absent),
          Feature(name: 'kvm', state: FeatureState.absent),
          Feature(name: 'vm-pool', state: FeatureState.absent),
          Feature(name: 'filter', state: FeatureState.absent),
        ],
      ),
    );
    await tester.tap(find.byKey(const Key('installation-step')));
    await tester.pump();
    expect(it.asked.single, isA<FullInstallation>());
  });
}
