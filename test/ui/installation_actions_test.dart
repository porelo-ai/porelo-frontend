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
  Machine machine = _wsl,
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
            machine: machine,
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

const _overSsh = Machine(
  name: 'alpha',
  socketPath: '/unused',
  host: 'person@alpha.example.org',
  remoteSocket: '/run/user/1000/porelo/porelod.sock',
);

/// A run on [machine] whose commands answer with the lines of [answers] in turn, the login's own first.
InstallationRun _runWith(Machine machine, MachineInstallation installation, List<List<Map<String, Object?>>> answers) {
  var next = 0;
  return installation.runOr(
    () => InstallationRun(
      EntryWay.to(machine)!,
      start: (command) async {
        final entry = EntryProcess(command);
        final login = command.last.contains('porelo-account');
        final lines = login ? const <Map<String, Object?>>[] : answers[next++];
        scheduleMicrotask(() {
          if (login) entry.rawLine('porelo-account alice 1000');
          lines.forEach(entry.line);
          entry.end(0);
        });
        return entry;
      },
    ),
  );
}

Map<String, Object?> _planOf(List<String> parts) => {
  'state': 'plan',
  'steps': [
    for (final part in parts) {'task': part, 'text': 'Doing $part', 'seconds': 5, 'part': part},
  ],
};

const _unneeded = <String, Object?>{
  'state': 'unneeded',
  'packages': ['podman', 'uidmap'],
  'groups': ['porelo-people'],
  'people': ['alice'],
  'msg': "Nothing on this machine needs these parts of Porelo's set-up any more.",
};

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

Finder _button(String feature, String words) =>
    find.descendant(of: find.byKey(ValueKey<String>('feature-act $feature')), matching: find.text(words));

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

  testWidgets('each feature offers the change its state allows', (tester) async {
    await _page(tester, said: _local);
    expect(tester.widget<TextButton>(find.byKey(const ValueKey<String>('feature-act matrix'))).child, isA<Text>());
    expect(
      find.descendant(of: find.byKey(const ValueKey<String>('feature-act forge')), matching: find.text('Install')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byKey(const ValueKey<String>('feature-act matrix')), matching: find.text('Take out')),
      findsOneWidget,
    );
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
                  {'task': 'forge', 'text': 'Installing the forge', 'seconds': 120, 'part': 'forge'},
                ],
              })
              ..end(0),
          );
          return entry;
        },
      ),
    );
    await tester.runAsync(() => run.plan(const InstallFeature('forge'), kind: InstallationKind.host));
    await tester.pump();
    expect(
      find.text('• Installing the forge (2 minutes)'),
      findsOneWidget,
      reason: 'the plan shows before anything runs',
    );
    expect(tester.widget<TextButton>(find.byKey(const ValueKey<String>('feature-act forge'))).onPressed, isNull);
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

  // Harm: a person on a computer with Porelo alone can install nothing from the window.
  testWidgets('with Porelo alone, every absent feature offers Install', (tester) async {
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
    for (final name in featureOrder) {
      expect(_button(name, 'Install'), findsOneWidget, reason: name);
    }
    await tester.tap(find.byKey(const ValueKey<String>('feature-act matrix')));
    await tester.pump();
    expect((it.asked.single as InstallFeature).feature, 'matrix');
  });

  // Harm: what stood there before Porelo is taken out, or a feature Porelo set nothing up in offers to be taken out.
  testWidgets('each partial state and what stood before Porelo offer only what can be done', (tester) async {
    await _page(
      tester,
      said: const Installation(
        kind: InstallationKind.minimal,
        features: <Feature>[
          Feature(name: 'matrix', state: FeatureState.partial, missing: ['its gate', 'the group porelo-matrix']),
          Feature(name: 'forge', state: FeatureState.partial, stopped: 'installing'),
          Feature(name: 'kvm', state: FeatureState.installed, before: true),
          Feature(name: 'vm-pool', state: FeatureState.partial, stopped: 'removing'),
          Feature(name: 'filter', state: FeatureState.installed),
        ],
      ),
    );
    expect(_button('matrix', 'Install'), findsOneWidget);
    // Harm: a line without the login, which is not known here, is typed and refused.
    expect(find.byKey(const ValueKey<String>('feature-command matrix')), findsNothing);
    expect(find.textContaining('its gate, the group porelo-matrix'), findsOneWidget);
    expect(_button('forge', 'Install'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('feature-act kvm')), findsNothing);
    expect(find.byKey(const ValueKey<String>('feature-command kvm')), findsNothing);
    expect(find.textContaining('already on this machine'), findsOneWidget);
    expect(_button('vm-pool', 'Take out'), findsOneWidget);
    expect(_button('filter', 'Take out'), findsOneWidget);
  });

  // Harm: the set-up goes, or its removal starts, without the person's answer; or a closed question blocks the page.
  testWidgets('the last removal asks once whether the set-up goes too, and each answer does what it says', (
    tester,
  ) async {
    for (final (key, arguments) in [
      ('setup-question-take-out', ['remove', 'matrix', '--with-setup']),
      ('setup-question-keep', ['remove', 'matrix']),
      ('setup-question-leave', null),
    ]) {
      final it = await _page(tester, said: _local, machine: _overSsh);
      final run = _runWith(_overSsh, it.installation, [
        [
          _planOf(['matrix']),
          _unneeded,
        ],
        [
          _planOf(['matrix', 'setup']),
        ],
      ]);
      await tester.runAsync(() => run.plan(const RemoveFeature('matrix'), kind: InstallationKind.local));
      await tester.pump();
      await tester.pump();
      it.installation.forget();
      it.installation.said = _local;
      await tester.pump();
      expect(find.byKey(const Key('setup-question')), findsOneWidget, reason: 'one question, whatever is redrawn');
      expect(find.byKey(const Key('installation-go')), findsNothing, reason: 'nothing starts before the answer');
      expect(find.textContaining('podman, uidmap'), findsOneWidget);
      expect(
        tester.widget<SelectableText>(find.byKey(const ValueKey<String>('setup-question-command'))).data,
        'sudo /usr/libexec/porelo-host/installation remove --with-setup',
      );
      await tester.runAsync(() async {
        await tester.tap(find.byKey(Key(key)));
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.byKey(const Key('setup-question')), findsNothing);
      expect(run.action?.arguments, arguments, reason: key);
      expect(run.phase, arguments == null ? InstallationRunPhase.idle : InstallationRunPhase.planned);
      await tester.pumpWidget(const SizedBox());
    }
  });

  // Harm: a machine meant as a host for several people becomes one person's computer, and nobody was told before.
  testWidgets('a first install over ssh says what the machine becomes, and no other plan does', (tester) async {
    for (final (machine, kind, parts, said) in [
      (_overSsh, InstallationKind.minimal, ['setup', 'matrix'], true),
      (_overSsh, InstallationKind.local, ['matrix'], false),
      (_overSsh, InstallationKind.host, ['setup', 'matrix'], false),
      (_wsl, InstallationKind.minimal, ['setup', 'matrix'], false),
    ]) {
      final it = await _page(tester, said: _local, machine: machine);
      final run = _runWith(machine, it.installation, [
        [_planOf(parts)],
      ]);
      await tester.runAsync(() => run.plan(const InstallFeature('matrix'), kind: kind));
      await tester.pump();
      expect(find.byKey(const Key('installation-go')), findsOneWidget);
      expect(
        find.byKey(const Key('installation-run-own-computer')),
        said ? findsOneWidget : findsNothing,
        reason: '${machine.name} $kind $parts',
      );
      await tester.pumpWidget(const SizedBox());
    }
  });
}
