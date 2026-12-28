// Linux only: the replacement lock guard runs a Dart child using POSIX file locks and chmod.
@Tags(['linux'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/host_runs.dart';
import 'package:porelo_frontend/src/app/host_progress.dart';
import 'package:porelo_frontend/src/app/host_session.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/tunnel.dart';
import 'package:porelo_frontend/src/ui/host_dialog.dart';
import 'package:porelo_host/porelo_host.dart' as host;

import '../features/support/world.dart' show FakeBackend, World;
import '../support/host_process.dart';
import '../support/host_organization.dart';
import '../support/host_admin.dart';

class _Tunnels extends Tunnels {
  final requested = <Machine>[];
  @override
  Future<bool> raiseFor(Machine machine, {bool onItsOwn = false}) async {
    requested.add(machine);
    return true;
  }
}

class _RestoredRuns extends HostRuns {
  _RestoredRuns(super.machines, {super.environment, super.hostAccess});
  final commands = <List<String>>[];
  @override
  HostSession sessionFor(String project, HostUpRecord record) => HostSession(
    executable: 'fake',
    arguments: record.takeDownArguments(),
    start: (_, arguments) async {
      commands.add(arguments);
      final process = HostProcess();
      process.end(65);
      return process;
    },
  );
}

Future<({Settings settings, Machines machines, HostRuns runs, _Tunnels tunnels})> _restore() async {
  final settings = Settings(
    MemorySettingsStore({
      'hostUps': {
        'demo': HostUpRecord(
          host: 'demo',
          hostName: 'orchard',
          givenAddress: '203.0.113.7',
          givenHostKey: hostKey,
          publicKey: '/keys/person.pub',
          preparedHost: host.PreparedHost.read(hostValues()),
        ).stored,
      },
      'machines': [
        const Machine(
          name: 'demo server',
          kind: 'host',
          hostProject: 'demo',
          host: 'worker@203.0.113.7',
          remoteSocket: '/run/user/1007/porelo/porelod.sock',
          socketPath: '/unused',
        ).stored,
      ],
    }),
  );

  await settings.load();
  final tunnels = _Tunnels();
  final machines = Machines(settings, reach: (_) => FakeBackend(const []), tunnels: tunnels);

  await machines.load();
  final fixture = HostFixture();
  final access = await fixture.access(settings);
  final runs = _RestoredRuns(machines, hostAccess: access, environment: {'XDG_STATE_HOME': Directory.systemTemp.path});

  return (settings: settings, machines: machines, runs: runs, tunnels: tunnels);
}

void main() {
  void dispose(({Settings settings, Machines machines, HostRuns runs, _Tunnels tunnels}) state) {
    state.runs.dispose();
    state.machines.dispose();
    state.settings.dispose();
    state.tunnels.dispose();
  }

  // Harm: a machine goes with a project on it and nobody was told what is safe; or an admin on another computer, who kept
  // nothing from setting it up, cannot take Porelo off.
  testWidgets('taken off by the card, the dialog names what stands on it', (tester) async {
    final settings = Settings(MemorySettingsStore());
    final machines = Machines(settings, reach: (_) => FakeBackend(const []), tunnels: _Tunnels());
    addTearDown(machines.dispose);
    addTearDown(settings.dispose);
    final access = await (HostFixture()..orchardProjects = const ['demo']).access(settings);
    final commands = <List<String>>[];
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: HostDialog(
          project: 'orchard',
          machines: machines,
          settings: settings,
          hostAccess: access,
          takeDownOnly: true,
          fromTheCard: const HostUpRecord(
            hostName: 'orchard',
            givenAddress: '203.0.113.7',
            givenHostKey: hostKey,
            publicKey: personKey,
          ),
          start: (_, arguments) async {
            if (arguments.contains('--memberships')) return _emptyMemberships();
            commands.add(arguments);
            return HostProcess()..end(65);
          },
        ),
      ),
    );
    await World.settle(tester);
    final words = tester.widget<Text>(find.byKey(const Key('host-projects-left'))).data!;
    expect(words, allOf(contains('demo'), contains('central forge')));
    expect(tester.widget<FilledButton>(find.byKey(const Key('host-confirm-down'))).onPressed, isNull);
    expect(find.byKey(const Key('host-lists-only')), findsOneWidget);
    expect(commands, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // Harm: a failed or interrupted take-down loses the only record that takes Porelo off the server.
  for (final confirmed in [false, true]) {
    testWidgets('${confirmed ? 'confirmed' : 'refused'} take-down ${confirmed ? 'clears' : 'keeps'} the kept setup', (
      tester,
    ) async {
      final state = (await tester.runAsync(_restore))!;
      addTearDown(() => dispose(state));
      final before = state.settings.hostUp('demo')!.stored;
      final process = HostProcess();
      final commands = <List<String>>[];
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: HostDialog(
            project: 'demo',
            machines: state.machines,
            settings: state.settings,
            hostRuns: state.runs,
            takeDownOnly: true,
            readHostProgress: (_) async => const HostProgress(),
            start: (_, arguments) async {
              if (arguments.contains('--memberships')) return _emptyMemberships();
              commands.add(arguments);
              return process;
            },
          ),
        ),
      );
      await World.settle(tester);
      expect(commands, isEmpty, reason: 'opening the dialog takes nothing down');
      await tester.tap(find.byKey(const Key('host-confirm-down')));
      await World.settle(tester);
      process.line(host.Step('take-off', confirmed ? host.StepState.done : host.StepState.refused));
      process.end(confirmed ? 0 : 65);
      await World.settle(tester);
      // The restored machine queue belongs to runAsync; its mutation then returns to the widget clock.
      await tester.runAsync(() async {});
      await World.settle(tester);
      expect(commands.single, containsAllInOrder(['down', '--host-name', 'orchard']));
      expect(commands.single, isNot(contains('--identity')));
      if (confirmed) {
        expect(state.settings.hostUp('demo'), isNull);
        expect(state.machines.all.where((m) => m.hostProject == 'demo'), isEmpty);
      } else {
        expect(state.settings.hostUp('demo')!.stored, before);
        expect(state.machines.all.where((m) => m.hostProject == 'demo'), hasLength(1));
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  // Harm: a command that merely ended reads as Porelo being off the server.
  test('exit zero without the confirming line retains recovery', () async {
    final state = await _restore();
    addTearDown(() => dispose(state));
    final process = HostProcess();
    final session = HostSession(executable: 'fake', arguments: const [], start: (_, _) async => process);
    addTearDown(session.dispose);
    final pending = session.down();
    process.end(0);
    await pending;
    await state.runs.confirmDown('demo', session);
    expect(state.settings.hostUp('demo'), isNotNull);
  });
}

HostProcess _emptyMemberships() => HostProcess()
  ..line(const host.Step('org-status', host.StepState.done, words: '{"persons":[]}'))
  ..end(0);
