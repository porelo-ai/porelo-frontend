import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/ui/expandable_list_row.dart';

import '../features/support/world.dart';

Future<void> _openInstallation(WidgetTester tester, [void Function(FakeBackend backend)? given]) async {
  tester.view
    ..physicalSize = const Size(1280, 800)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await World.startBackend(World.work);
  given?.call(World.backend);
  await World.startApp(tester);
  World.shell.choosePlace(
    ShellPlace(Section.machine, machine: World.machines.current, machineSection: MachineSection.installation),
  );
  await World.settle(tester);
}

String _state(WidgetTester tester, String feature) {
  final row = find.byKey(ValueKey<String>('feature $feature'));
  expect(row, findsOneWidget, reason: feature);
  return [
    for (final text in tester.widgetList<Text>(find.descendant(of: row, matching: find.byType(Text)))) text.data ?? '',
  ].join(' | ');
}

void main() {
  // Harm: a machine whose porelo cannot say what is installed reads as one with nothing installed, so a person
  // installs a feature that is there, or believes their chat or forge is gone.
  testWidgets('a refused installation answer says it could not be read, and never absent', (tester) async {
    await _openInstallation(
      tester,
      (backend) => backend.installationRefused = const FeatureNotSupported('Installation'),
    );
    expect(find.textContaining('Could not read what is installed'), findsOneWidget);
    expect(find.textContaining('older than this window'), findsOneWidget);
    expect(find.text('absent'), findsNothing, reason: 'no feature is said to be absent');
    expect(find.byKey(const ValueKey<String>('feature matrix')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  // Harm: the person sees that porelo refused, but not what to mend on the machine.
  testWidgets('an installation porelo cannot read is refused with porelo\'s reason', (tester) async {
    await _openInstallation(
      tester,
      (backend) => backend.installationRefused = const DaemonRefusal('org.porelo.machine.InstallationUnread', {
        'reason': '/etc/porelo-host/host.yml is not root\'s alone',
      }),
    );
    expect(find.textContaining('InstallationUnread: /etc/porelo-host/host.yml is not root'), findsOneWidget);
    expect(find.text('absent'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  // Harm: a feature whose record could not be read is taken for one that is not there.
  testWidgets('a feature whose record could not be read is said so, with the reason, and offers no change', (
    tester,
  ) async {
    await _openInstallation(
      tester,
      (backend) => backend.theInstallationItReports = const Installation(
        kind: InstallationKind.local,
        features: <Feature>[
          Feature(name: 'matrix', state: FeatureState.installed),
          Feature(
            name: 'forge',
            state: FeatureState.unread,
            reason: 'forge.json names a state "half" it does not know.',
          ),
          Feature(name: 'kvm', state: FeatureState.absent),
          Feature(name: 'vm-pool', state: FeatureState.partial, stopped: 'installing'),
          Feature(name: 'filter', state: FeatureState.installing),
        ],
      ),
    );
    expect(_state(tester, 'matrix'), contains('installed'));
    expect(
      _state(tester, 'forge'),
      allOf(contains('could not read'), contains('does not know'), isNot(contains('absent'))),
    );
    expect(find.byKey(const ValueKey<String>('feature-show-command forge')), findsNothing);
    expect(_state(tester, 'kvm'), contains('absent'));
    expect(_state(tester, 'vm-pool'), contains('Its install stopped halfway'));
    expect(_state(tester, 'filter'), contains('being installed now'));
    expect(
      find.byKey(const ValueKey<String>('feature-show-command filter')),
      findsNothing,
      reason: 'a run is going on',
    );
    // Harm: a second change is typed while one runs, and the two step on each other.
    expect(find.byKey(const ValueKey<String>('feature-show-command kvm')), findsNothing, reason: 'a run is going on');
    expect(
      find.byKey(const ValueKey<String>('feature-show-command matrix')),
      findsNothing,
      reason: 'a run is going on',
    );
    expect(tester.takeException(), isNull);
  });

  // Harm: a feature left out of the answer silently vanishes from the page and reads as never there.
  testWidgets('a feature porelo did not name is listed as not read', (tester) async {
    await _openInstallation(
      tester,
      (backend) => backend.theInstallationItReports = const Installation(
        kind: InstallationKind.host,
        features: <Feature>[Feature(name: 'matrix', state: FeatureState.installed)],
      ),
    );
    expect(_state(tester, 'filter'), allOf(contains('could not read'), contains('Porelo did not name it')));
    expect(tester.takeException(), isNull);
  });

  // Harm: gVisor of an old release reads as fit for a task, or a machine whose porelo knows none as one without it.
  for (final (feature, said) in const <(Feature, List<String>)>[
    (Feature(name: 'gvisor', state: FeatureState.installed), ['gVisor', 'installed']),
    (Feature(name: 'gvisor', state: FeatureState.absent), ['gVisor', 'absent']),
    (
      Feature(name: 'gvisor', state: FeatureState.partial, missing: ['the release 20261201.0']),
      ['gVisor', 'Missing: the release 20261201.0'],
    ),
    (Feature(name: 'matrix', state: FeatureState.installed), ['gVisor', 'could not read', 'Porelo did not name it']),
  ]) {
    testWidgets('gVisor is listed where porelo says ${feature.name} is ${feature.state.name}', (tester) async {
      await _openInstallation(
        tester,
        (backend) => backend.theInstallationItReports = Installation(kind: InstallationKind.host, features: [feature]),
      );
      expect(_state(tester, 'gvisor'), allOf(said.map(contains).toList()));
      expect(tester.takeException(), isNull);
    });
  }

  // Harm: a removal refused by a holder comes as a surprise, or a holder's lock with no record is hidden.
  testWidgets('a held feature names each holder, and each change shows its console line', (tester) async {
    final before = desk;
    desk = LinuxDesk({...before.environment, 'USER': 'alice'});
    addTearDown(() => desk = before);
    await _openInstallation(
      tester,
      (backend) => backend.theInstallationItReports = const Installation(
        kind: InstallationKind.local,
        features: <Feature>[
          Feature(
            name: 'forge',
            state: FeatureState.installed,
            holders: <FeatureHolder>[
              FeatureHolder(holder: 'porelod', user: 'alice', pid: 4242, why: 'lends a forge token to one task'),
              FeatureHolder(user: 'bob', pid: 5151, comm: 'python3'),
            ],
          ),
          Feature(name: 'matrix', state: FeatureState.absent),
          Feature(name: 'kvm', state: FeatureState.absent),
          Feature(name: 'vm-pool', state: FeatureState.absent),
          Feature(name: 'filter', state: FeatureState.installed),
        ],
      ),
    );
    final forge = _state(tester, 'forge');
    expect(forge, contains('In use by porelod, account alice (process 4242): lends a forge token to one task'));
    expect(forge, contains('In use by python3, account bob (process 5151)'));
    // Harm: the page shows a console line for every feature, and nobody can tell it from what a button does.
    expect(find.textContaining('pkexec'), findsNothing);
    for (final name in ['forge', 'matrix']) {
      await World.tapInView(tester, 'feature-show-command $name');
    }
    String line(String key) => tester.widget<SelectableText>(find.byKey(ValueKey<String>(key))).data!;
    expect(line('feature-command forge'), endsWith('/usr/libexec/porelo-host/installation remove forge'));
    // Harm: the line typed names no login, and the entry refuses it.
    expect(line('feature-command matrix'), endsWith('installation install matrix --person alice'));
    expect(tester.takeException(), isNull);
  });

  // Harm: states and buttons begin at another place in each row, so the list cannot be read down.
  for (final width in const [1280.0, 390.0]) {
    testWidgets('at ${width.toInt()} the states stand in one column and the actions in another', (tester) async {
      await _openInstallation(
        tester,
        (backend) => backend.theInstallationItReports = const Installation(
          kind: InstallationKind.host,
          features: <Feature>[
            Feature(name: 'matrix', state: FeatureState.installed),
            Feature(name: 'forge', state: FeatureState.absent),
            Feature(name: 'kvm', state: FeatureState.installed, before: true),
            Feature(name: 'filter', state: FeatureState.installed),
          ],
        ),
      );
      tester.view.physicalSize = Size(width, 1600);
      await World.settle(tester);
      double left(Finder what) => tester.getTopLeft(what).dx;
      Finder within(String name, Finder what) =>
          find.descendant(of: find.byKey(ValueKey<String>('feature $name')), matching: what);
      final names = ['matrix', 'forge', 'kvm', 'filter'];
      expect({for (final name in names) left(within(name, find.byType(StateChip)))}, hasLength(1));
      final acts = {
        for (final name in ['matrix', 'forge', 'filter']) left(find.byKey(ValueKey<String>('feature-act $name'))),
      };
      expect(acts, hasLength(1));
      expect(find.byKey(const ValueKey<String>('feature-act kvm')), findsNothing);
      if (width > 1000) expect(tester.getTopRight(within('kvm', find.byType(StateChip))).dx, lessThan(acts.single));
      expect(tester.takeException(), isNull);
    });
  }

  // Harm: one machine lacks the entry, so its installation cannot be seen from the window.
  testWidgets('every machine lists its Installation entry in the tree', (tester) async {
    tester.view
      ..physicalSize = const Size(1280, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await World.startBackend(World.work);
    await World.startApp(tester);
    final machine = World.machines.current;
    await World.tapInView(tester, 'rail ${ShellPlace.machineKey(machine.name)}');
    expect(find.byKey(ValueKey<String>('rail ${ShellPlace.machineKey(machine.name)} installation')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
