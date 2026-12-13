import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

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
      (backend) => backend.installationRefused = const VarlinkException('org.porelo.machine.InstallationUnread', {
        'reason': '/etc/porelo-host/host.yml is not root\'s alone',
      }),
    );
    expect(find.textContaining('InstallationUnread: /etc/porelo-host/host.yml is not root'), findsOneWidget);
    expect(find.text('absent'), findsNothing);
    expect(find.byKey(const Key('installation-minimal-words')), findsNothing, reason: 'never read as minimal');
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
    expect(find.byKey(const Key('installation-kind')), findsOneWidget);
    expect(_state(tester, 'matrix'), contains('installed'));
    expect(
      _state(tester, 'forge'),
      allOf(contains('could not read'), contains('does not know'), isNot(contains('absent'))),
    );
    expect(find.byKey(const ValueKey<String>('feature-command forge')), findsNothing);
    expect(_state(tester, 'kvm'), contains('absent'));
    expect(_state(tester, 'vm-pool'), contains('its install stopped halfway'));
    expect(_state(tester, 'filter'), contains('being installed now'));
    expect(find.byKey(const ValueKey<String>('feature-command filter')), findsNothing, reason: 'a run is going on');
    // Harm: a second change is typed while one runs, and the two step on each other.
    expect(find.byKey(const ValueKey<String>('feature-command kvm')), findsNothing, reason: 'a run is going on');
    expect(find.byKey(const ValueKey<String>('feature-command matrix')), findsNothing, reason: 'a run is going on');
    expect(find.byKey(const ValueKey<String>('installation-step-command')), findsNothing);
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

  // Harm: a removal refused by a holder comes as a surprise, or a holder's lock with no record is hidden.
  testWidgets('a held feature names each holder, and each change shows its console line', (tester) async {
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
    expect(forge, contains('Held by 2:'));
    expect(forge, contains('porelod (alice): lends a forge token to one task'));
    expect(forge, contains('python3 (bob), process 5151: gave no reason'));
    String line(String key) => tester.widget<SelectableText>(find.byKey(ValueKey<String>(key))).data!;
    expect(line('feature-command forge'), endsWith('/usr/libexec/porelo-host/installation remove forge'));
    expect(line('feature-command matrix'), endsWith('/usr/libexec/porelo-host/installation install matrix'));
    expect(tester.takeException(), isNull);
  });

  // Harm: a person on a minimal installation is offered a feature that cannot be installed there.
  testWidgets('a minimal installation says chat and plans need the full one, and offers no feature', (tester) async {
    await _openInstallation(tester);
    expect(find.byKey(const Key('installation-minimal-words')), findsOneWidget);
    // Harm: the window names another step than porelo and the planner do.
    expect(
      tester.widget<Text>(find.byKey(const Key('installation-step-words'))).data,
      'Install the full installation, so this computer can chat and plan.',
    );
    expect(
      tester.widget<SelectableText>(find.byKey(const ValueKey<String>('installation-step-command'))).data,
      'sudo /usr/libexec/porelo-host/installation full --person alice',
    );
    expect(find.textContaining('Type it in a terminal'), findsOneWidget);
    for (final feature in ['matrix', 'forge', 'kvm', 'vm-pool', 'filter']) {
      expect(_state(tester, feature), contains('absent'));
      expect(find.byKey(ValueKey<String>('feature-command $feature')), findsNothing, reason: feature);
    }
    expect(tester.takeException(), isNull);
  });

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
