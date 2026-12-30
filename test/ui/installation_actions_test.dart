import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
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
  double width = 1280,
  VoidCallback? onReadAgain,
}) async {
  tester.view
    ..physicalSize = Size(width, 800)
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
            onReadAgain: onReadAgain ?? () {},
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

  // Harm: a person on a host cannot change a feature there, or reads which kind it is in words that mean nothing.
  testWidgets('each feature offers the change its state allows, on every kind of installation', (tester) async {
    for (final kind in InstallationKind.values) {
      await _page(
        tester,
        said: Installation(
          kind: kind,
          features: const <Feature>[
            Feature(name: 'matrix', state: FeatureState.installed),
            Feature(name: 'forge', state: FeatureState.absent),
            Feature(name: 'kvm', state: FeatureState.installed, before: true),
          ],
        ),
      );
      expect(_button('matrix', 'Take out'), findsOneWidget, reason: '$kind');
      expect(_button('forge', 'Install'), findsOneWidget, reason: '$kind');
      expect(find.byKey(const ValueKey<String>('feature-act kvm')), findsNothing, reason: '$kind');
      expect(find.textContaining(RegExp('minimal|full installation', caseSensitive: false)), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  // Harm: a second change is started while one runs, and the two step on each other.
  testWidgets('while a change is planned or runs, no other change is offered', (tester) async {
    final it = await _page(
      tester,
      said: Installation(kind: InstallationKind.host, features: _local.features),
    );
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
    await tester.pump();
    expect(find.byKey(const Key('installation-plan-dialog')), findsOneWidget);
    expect(find.text('Installing the forge'), findsOneWidget, reason: 'the plan shows before anything runs');
    expect(tester.widget<TextButton>(find.byKey(const ValueKey<String>('feature-act forge'))).onPressed, isNull);
    expect(find.byKey(const Key('installation-go')), findsOneWidget, reason: 'the planned change waits for its yes');
    expect(find.text('It runs as root in the distribution.'), findsOneWidget);

    // Harm: a plan the person does not want holds every other change of the machine.
    await tester.tap(find.byKey(const Key('installation-not-now')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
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
      tester.widget<Text>(find.byKey(const Key('installation-run-note 0'))).data,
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
          Feature(name: 'gvisor', state: FeatureState.absent),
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
    expect(find.byKey(const ValueKey<String>('feature-show-command matrix')), findsNothing);
    expect(find.textContaining('its gate, the group porelo-matrix'), findsOneWidget);
    expect(_button('forge', 'Install'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('feature-act kvm')), findsNothing);
    expect(find.byKey(const ValueKey<String>('feature-show-command kvm')), findsNothing);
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

  // Harm: a person is told a line to take the set-up out later that their machine does not take.
  testWidgets('the question names the line of the machine it is asked of', (tester) async {
    for (final machine in [_wsl, Machine.local()]) {
      final it = await _page(tester, said: _local, machine: machine);
      final run = _runWith(machine, it.installation, [
        [
          _planOf(['matrix']),
          _unneeded,
        ],
      ]);
      await tester.runAsync(() => run.plan(const RemoveFeature('matrix'), kind: InstallationKind.local));
      await tester.pump();
      await tester.pump();
      expect(
        tester.widget<SelectableText>(find.byKey(const ValueKey<String>('setup-question-command'))).data,
        setupRemovalCommand(machine),
        reason: machine.name,
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  // Harm: the page asks to take out what a host or another feature still needs, or waits for an answer never asked.
  testWidgets('a removal that leaves the set-up needed asks nothing and can be started', (tester) async {
    for (final (kind, lines) in [
      (InstallationKind.local, <Map<String, Object?>>[]),
      (InstallationKind.host, [_unneeded]),
    ]) {
      final it = await _page(tester, said: _local);
      final run = _runWith(_wsl, it.installation, [
        [
          _planOf(['matrix']),
          ...lines,
        ],
      ]);
      await tester.runAsync(() => run.plan(const RemoveFeature('matrix'), kind: kind));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('setup-question')), findsNothing, reason: '$kind');
      expect(find.byKey(const Key('installation-go')), findsOneWidget, reason: '$kind');
      await tester.tap(find.byKey(const Key('installation-show-command')));
      await tester.pump();
      final command = find.descendant(
        of: find.byKey(const Key('installation-command')),
        matching: find.byType(SelectableText),
      );
      expect(
        tester.widget<SelectableText>(command).data,
        'wsl.exe -d Ubuntu -u root --exec /usr/libexec/porelo-host/installation remove matrix',
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  // Harm: a person cannot read what is missing, or which half of a change was left, on a narrow window.
  testWidgets('what a partial feature misses is read whole at a narrow width', (tester) async {
    await _page(
      tester,
      width: 390,
      said: const Installation(
        kind: InstallationKind.local,
        features: <Feature>[
          Feature(
            name: 'matrix',
            state: FeatureState.partial,
            missing: ['its gate', 'the group porelo-matrix', 'its settings', 'its bridge to the message filter'],
          ),
          Feature(name: 'forge', state: FeatureState.partial, stopped: 'installing'),
        ],
      ),
    );
    for (final words in ['its bridge to the message filter', 'install stopped halfway']) {
      final text = find.textContaining(words);
      expect(text, findsOneWidget);
      expect(tester.renderObject<RenderParagraph>(text).didExceedMaxLines, isFalse, reason: words);
    }
  });

  // Harm: a program whose pipes a child still holds stops the page for ever, or is read on after the window closed.
  testWidgets('a program that left its pipes open ends the reading, and nothing is read after dispose', (tester) async {
    for (final (machine, words) in [(_overSsh, 'porelo-account alice 1000'), (_wsl, '{"v": 1, "state": "note"}')]) {
      for (final disposed in [false, true]) {
        final started = <EntryProcess>[];
        final run = InstallationRun(
          EntryWay.to(machine)!,
          start: (command) async {
            final entry = EntryProcess(command);
            started.add(entry);
            return entry;
          },
        );
        unawaited(run.plan(const InstallFeature('forge'), kind: InstallationKind.minimal));
        await tester.pump();
        final entry = started.single..rawLine(words);
        await tester.pump();
        expect(entry.read, isTrue);
        if (disposed) run.dispose();
        entry.leave(0);
        await tester.pump();
        if (!disposed) await tester.pump(const Duration(seconds: 3));
        // The binding itself fails on a timer left at the end.
        expect(entry.read, isFalse, reason: '${machine.name}, disposed: $disposed');
        if (!disposed) {
          run.dispose();
          await tester.pump();
          expect(started.last.read, isFalse);
        }
      }
    }
  });

  // Harm: a machine meant as a host for several people becomes one person's computer, and nobody was told before.
  testWidgets('a first install over ssh says what the machine becomes, and no other plan does', (tester) async {
    for (final (machine, kind, parts, said) in [
      (_overSsh, InstallationKind.minimal, ['setup', 'matrix'], true),
      (_overSsh, InstallationKind.local, ['matrix'], false),
      (_overSsh, InstallationKind.host, ['setup', 'matrix'], false),
      (_wsl, InstallationKind.minimal, ['setup', 'matrix'], false),
      (Machine.local(), InstallationKind.minimal, ['setup', 'matrix'], false),
    ]) {
      final it = await _page(
        tester,
        said: Installation(kind: kind, features: _local.features),
        machine: machine,
      );
      final run = _runWith(machine, it.installation, [
        [_planOf(parts)],
      ]);
      await tester.runAsync(() => run.plan(const InstallFeature('matrix'), kind: kind));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('installation-go')), findsOneWidget);
      await tester.tap(find.byKey(const Key('installation-show-command')));
      await tester.pump();
      final command = find.descendant(
        of: find.byKey(const Key('installation-command')),
        matching: find.byType(SelectableText),
      );
      expect(
        tester.widget<SelectableText>(command).data,
        consoleCommand(machine, InstallFeature('matrix', person: kind == InstallationKind.host ? null : 'alice')),
      );
      expect(
        find.byKey(const Key('installation-run-own-computer')),
        said ? findsOneWidget : findsNothing,
        reason: '${machine.name} $kind $parts',
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  // Harm: a person cannot tell how far a run as root has got, and starts something over it or cuts it off.
  testWidgets('a running installation shows what is done, what runs and what is still to come', (tester) async {
    final ticks = <Timer>[];
    await runZoned(
      () async {
        final it = await _page(tester, said: _local);
        late EntryProcess entry;
        var here = DateTime.utc(2026, 12, 13, 8);
        final run = it.installation.runOr(
          () => InstallationRun(
            EntryWay.to(_wsl)!,
            start: (command) async => entry = EntryProcess(command),
            now: () => here,
          ),
        );
        await tester.runAsync(() async {
          unawaited(run.follow('20261213T101731Z-f553c3d6'));
          await Future<void>.delayed(const Duration(milliseconds: 20));
          entry
            ..line({'state': 'run', 'run': '20261213T101731Z-f553c3d6', 'now': '2026-12-13T08:00:00.000Z'})
            ..line(_planOf(['setup', 'matrix', 'forge']))
            ..line({'state': 'started', 'task': 'setup', 'msg': '', 'text': 'Doing setup', 'seconds': 5})
            ..line({'state': 'step', 'task': 'setup', 'result': 'done'})
            ..line({'state': 'started', 'task': 'matrix', 'msg': '', 'at': '2026-12-13T07:59:58.000Z'})
            ..line({'state': 'started', 'task': 'Start the gate', 'msg': ''});
          await Future<void>.delayed(const Duration(milliseconds: 20));
        });
        await tester.pump();
        for (final part in ['setup', 'matrix', 'forge']) {
          expect(find.byKey(ValueKey<String>('installation-step $part')), findsOneWidget, reason: part);
        }
        expect(find.text('running for 2 s'), findsOneWidget);
        String left() => tester.widget<Text>(find.byKey(const Key('installation-run-left'))).data!;
        expect(left(), 'about 8 s left in all');
        expect(find.text('Start the gate'), findsNothing);
        await tester.tap(find.byKey(const ValueKey<String>('installation-step-open matrix')));
        await tester.pump();
        expect(find.text('Start the gate'), findsOneWidget);
        here = here.add(const Duration(seconds: 2));
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('running for 4 s'), findsOneWidget, reason: 'the time moves with no line coming');
        expect(left(), 'about 6 s left in all');
        expect(ticks.single.isActive, isTrue);
        // Harm: a run cut off still looks as if it went on.
        await tester.runAsync(() async {
          entry.end(255);
          await Future<void>.delayed(const Duration(milliseconds: 20));
        });
        await tester.pump();
        expect(find.textContaining('running for'), findsNothing);
        expect(find.text('not known how it ended'), findsOneWidget);
        expect(find.byKey(const Key('installation-run-left')), findsNothing);
        expect(ticks.single.isActive, isFalse, reason: 'the panel still stands, and nothing moves in it');
      },
      zoneSpecification: ZoneSpecification(
        createPeriodicTimer: (self, parent, zone, period, run) {
          final timer = parent.createPeriodicTimer(zone, period, run);
          ticks.add(timer);
          return timer;
        },
      ),
    );
  });

  // Harm: a second change is started over one that still runs as root, or nothing can ever be changed again.
  testWidgets('a run lost sight of holds every change until it is read again or left', (tester) async {
    var again = 0;
    final it = await _page(tester, said: _local, width: 390, onReadAgain: () => again++);
    late EntryProcess entry;
    final kept = <String?>[];
    final run = it.installation.runOr(
      () =>
          InstallationRun(EntryWay.to(_wsl)!, start: (command) async => entry = EntryProcess(command), keep: kept.add),
    );
    await tester.runAsync(() async {
      unawaited(run.follow('20261213T101731Z-f553c3d6'));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      entry.end(255);
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pump();
    final act = find.byKey(const ValueKey<String>('feature-act forge'));
    expect(tester.widget<TextButton>(act).onPressed, isNull);
    expect(find.byKey(const Key('installation-run-holds')), findsOneWidget);
    await tester.tap(find.byKey(const Key('installation-run-read-again')));
    expect(again, 1);
    for (final leaves in [false, true]) {
      await tester.tap(find.byKey(const Key('installation-run-leave')));
      await tester.pumpAndSettle();
      expect(find.textContaining('may still go on'), findsWidgets);
      await tester.tap(find.byKey(Key(leaves ? 'leave-run-leave' : 'leave-run-keep')));
      await tester.pumpAndSettle();
      expect(kept, leaves ? [null] : isEmpty);
    }
    expect(find.byKey(const Key('installation-run-holds')), findsNothing);
    expect(tester.widget<TextButton>(act).onPressed, isNotNull);
  });

  // Harm: a feature is taken out or installed again on a state that is no longer so.
  testWidgets('features read before a run are said to be of before, and offer no change', (tester) async {
    final it = await _page(tester, said: _local);
    expect(find.byKey(const Key('installation-from-before')), findsNothing);
    it.installation.changedByARun();
    await tester.pump();
    expect(find.byKey(const Key('installation-from-before')), findsOneWidget);
    for (final name in featureOrder) {
      expect(find.byKey(ValueKey<String>('feature $name')), findsOneWidget);
      expect(find.byKey(ValueKey<String>('feature-act $name')), findsNothing, reason: name);
      expect(find.byKey(ValueKey<String>('feature-show-command $name')), findsNothing, reason: name);
    }
  });

  // Harm: a login that never answers leaves the window reading for ever, and no other change can be asked.
  testWidgets('a login that is not answered in time ends the asking', (tester) async {
    late EntryProcess entry;
    final run = InstallationRun(EntryWay.to(_overSsh)!, start: (command) async => entry = EntryProcess(command));
    addTearDown(run.dispose);
    unawaited(run.plan(const InstallFeature('forge'), kind: InstallationKind.minimal));
    await tester.pump(const Duration(seconds: 19));
    expect(run.busy, isTrue);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 3));
    expect(entry.command.first, contains('ssh'));
    expect(run.phase, InstallationRunPhase.broken);
    expect(run.problem, contains('no answer in time'));
  });
}
