import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/testing.dart';
import 'package:porelo_frontend/src/app/block_window.dart';
import 'package:porelo_frontend/src/app/host_access.dart';
import 'package:porelo_frontend/src/app/identity.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/operations.dart';
import 'package:porelo_frontend/src/app/porelo_organization_source.dart';
import 'package:porelo_frontend/src/app/task_view.dart' show TaskViews;
import 'package:porelo_frontend/src/app/session.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/ui/shell.dart';
import 'package:porelo_frontend/src/ui/shell_services.dart';
import 'package:porelo_frontend/src/ui/theme.dart';

import '../features/support/world.dart';
import '../support/organization_fixtures.dart';

/// Keeps every listener added and not removed yet, matched as [ChangeNotifier] matches them: by equality.
mixin _Counted on ChangeNotifier {
  final live = <VoidCallback>[];

  @override
  void addListener(VoidCallback listener) {
    live.add(listener);
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    live.remove(listener);
    super.removeListener(listener);
  }
}

class _CountedShell extends ShellModel with _Counted {}

class _CountedSessions extends Sessions with _Counted {}

class _CountedSettings extends Settings with _Counted {
  _CountedSettings() : super(MemorySettingsStore());
}

class _CountedOperations extends Operations with _Counted {
  _CountedOperations()
    : super(
        store: MemoryOperationsStore(file: File('/home/somebody/.local/state/porelo/operations.json')),
        open: (_) async {},
        saveDelay: Duration.zero,
      );
}

class _CountedMachines extends Machines with _Counted {
  _CountedMachines(super.settings, Directory home)
    : super(
        reach: (_) => World.backend,
        tunnels: FakeTunnels(),
        hostKeys: FakeHostKeys(),
        setup: FakeMachineSetup(home),
        poreloIsInstalledHere: () => true,
      );
}

class _CountedConnections extends FixtureConnections with _Counted {
  _CountedConnections() : super(['build']);
}

class _CountedHostAccess extends HostAccess with _Counted {
  _CountedHostAccess(String scratch)
    : super(source: FixtureOrganization(organizationFor('hana')), identity: () => null, scratch: scratch);
}

/// Porelo's own organization source, answering every question as refused, so the window sets its hooks on it.
class _RefusingPorelo extends PoreloOrganizationSource {
  _RefusingPorelo()
    : super(
        run: (program, arguments, {inDirectory, environment = const {}, input}) async =>
            (code: 65, out: jsonEncode({'reason': 'refused-state', 'words': 'refused in this test'}), err: ''),
      );
}

/// The services a shell is built with, where every one it may listen to counts its listeners.
class _Counting {
  _Counting._(this.services, this.notifiers);

  static Future<_Counting> make(ShellServices world) async {
    final home = Directory.systemTemp.createTempSync('shell-listeners-');
    addTearDown(() => home.deleteSync(recursive: true));
    final settings = _CountedSettings();
    await settings.load();
    final machines = _CountedMachines(settings, home);
    await machines.load();
    addTearDown(machines.dispose);
    final shell = _CountedShell();
    final sessions = _CountedSessions();
    addTearDown(sessions.dispose);
    final views = TaskViews();
    addTearDown(views.dispose);
    final operations = _CountedOperations();
    addTearDown(operations.dispose);
    final connections = _CountedConnections();
    final hostAccess = _CountedHostAccess(home.path);
    // Blocks of their own: the world's are ended with the app this test takes down to show its shell.
    final blocks = BlockWindow.of(
      (hostOf) {
        hostOf('one');
        return [FakeBlock(id: 'one', name: 'One')];
      },
      machines: machines,
      shell: shell,
      settings: settings,
    );
    addTearDown(blocks.dispose);
    final services = ShellServices(
      machines: machines,
      shell: shell,
      settings: settings,
      operations: operations,
      logs: world.logs,
      gate: world.gate,
      notifications: world.notifications,
      egress: world.egress,
      widening: world.widening,
      starting: world.starting,
      inventory: world.inventory,
      stopping: world.stopping,
      vault: world.vault,
      newerVersion: world.newerVersion,
      sessions: sessions,
      views: views,
      deleting: world.deleting,
      readiness: world.readiness,
      authentication: world.authentication,
      connections: world.connections,
      organizationSource: _RefusingPorelo(),
      identity: IdentityModel(
        Identity(run: (_, _, {inDirectory, environment = const {}, input}) async => (code: 65, out: '', err: '')),
      ),
      hostConnections: connections,
      hostAccess: hostAccess,
      pickAFile: world.pickAFile,
      pickAFolder: world.pickAFolder,
      runGitHere: world.runGitHere,
      thisComputer: world.thisComputer,
      backups: world.backups,
      narrowing: world.narrowing,
      held: world.held,
      blocks: blocks,
    );
    return _Counting._(services, <String, _Counted>{
      'machines': machines,
      'shell': shell,
      'settings': settings,
      'operations': operations,
      'sessions': sessions,
      'host connections': connections,
      'host access': hostAccess,
    });
  }

  final ShellServices services;
  final Map<String, _Counted> notifiers;

  /// How many listeners each notifier holds now, by name.
  Map<String, int> get counts => {for (final MapEntry(:key, :value) in notifiers.entries) key: value.live.length};

  PoreloOrganizationSource get source => services.organizationSource! as PoreloOrganizationSource;

  _CountedConnections get connections => services.hostConnections! as _CountedConnections;
}

Future<_Counting> _counting(WidgetTester tester) async {
  await World.startBackend(World.work);
  await World.startApp(tester);
  return _Counting.make(tester.widget<Shell>(find.byType(Shell)).services);
}

Future<void> _show(WidgetTester tester, ShellServices services, {Key? key}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: PoreloTheme.light,
      home: Shell(key: key, services: services),
    ),
  );
  await World.settle(tester);
}

void main() {
  // Harm: a listener the shell leaves on a service after it is gone calls into a disposed window, and a hook left set
  // asks a window that is no longer there.
  testWidgets('a disposed shell leaves no listener and no hook on what it was given', (tester) async {
    final counting = await _counting(tester);
    final before = counting.counts;

    await _show(tester, counting.services);
    final built = counting.counts;
    for (final name in ['machines', 'shell', 'settings', 'operations', 'sessions', 'host connections', 'host access']) {
      expect(built[name], greaterThan(before[name]!), reason: 'the shell listens to the $name');
    }
    expect(counting.services.shell.beforeNavigation, isNotNull);
    expect(counting.services.shell.blockAbove, isNotNull);
    expect(counting.source.prepareForgeWrite, isNotNull);
    expect(counting.source.confirmForgeHost, isNotNull);
    expect(counting.source.askForgeToken, isNotNull);
    expect(counting.services.identity!.core.askForgeToken, isNotNull);
    expect(counting.connections.listedOn, isNotNull);
    expect(counting.connections.handOnDeclared, isNotNull);
    expect(counting.services.blocks!.frame, isNotNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await World.settle(tester);

    expect(counting.counts, before, reason: 'every listener the shell added is removed');
    expect(counting.services.blocks!.frame, isNull);
    expect(counting.services.shell.beforeNavigation, isNull);
    expect(counting.services.shell.blockAbove, isNull);
    expect(counting.source.prepareForgeWrite, isNull);
    expect(counting.source.confirmForgeHost, isNull);
    expect(counting.source.askForgeToken, isNull);
    expect(counting.services.identity!.core.askForgeToken, isNull);
    expect(counting.connections.listedOn, isNull);
    expect(counting.connections.handOnDeclared, isNull);
    expect(counting.connections.handOnStage, isNull);
    expect(counting.connections.handOnChanges, isNull);
  });

  // Harm: a shell built again over the same services keeps the first one's listeners alive beside its own.
  testWidgets('a shell built again over the same services leaves none of the first one\'s listeners', (tester) async {
    final counting = await _counting(tester);
    final before = counting.counts;

    await _show(tester, counting.services, key: const ValueKey('first'));
    final once = counting.counts;
    await _show(tester, counting.services, key: const ValueKey('second'));
    expect(counting.counts, once, reason: 'the second shell listens as the first did, and the first no longer');
    // The first one let go after the second one set its hooks: it clears only what is still its own.
    expect(counting.services.shell.beforeNavigation, isNotNull);
    expect(counting.services.shell.blockAbove, isNotNull);
    expect(counting.source.prepareForgeWrite, isNotNull);
    expect(counting.source.confirmForgeHost, isNotNull);
    expect(counting.source.askForgeToken, isNotNull);
    expect(counting.services.identity!.core.askForgeToken, isNotNull);
    expect(counting.connections.listedOn, isNotNull);
    expect(counting.connections.handOnDeclared, isNotNull);
    expect(counting.services.blocks!.frame, isNotNull, reason: "the second shell's frame stays");

    await tester.pumpWidget(const SizedBox.shrink());
    await World.settle(tester);
    expect(counting.counts, before);
    expect(counting.services.blocks!.frame, isNull);
  });
}
