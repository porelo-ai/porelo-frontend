import 'dart:async';

import 'package:flutter/foundation.dart' show VoidCallback;

import '../telemetry/apart.dart';
import 'fleet_model.dart';
import 'identity.dart';
import 'machine_tools.dart';
import 'machines.dart';
import 'shell_model.dart';
import 'window_read_all.dart';

/// Asking every machine, and what the window shows besides, again: on a timer as often as the settings say, and by hand.
/// The state lives here, across calls, and goes with [dispose].
class WindowRefresh {
  /// Constructor taking the machines watched and the window's place, and the window's ways to read the refresh interval
  /// of the settings, to ask without questions, to find the identity and the machine its tools act on, to read each
  /// part again, to redraw, and whether the window is still open.
  WindowRefresh({
    required this.machines,
    required this.shell,
    required this.refreshSeconds,
    required this.quietly,
    required this.identity,
    required this.refreshOrganization,
    required this.askHostsAgain,
    required this.askForgeRecordsAgain,
    required this.readBlocks,
    required this.readIdentitiesHere,
    required this.readHostAccessAgain,
    required this.actedOn,
    required this.toolMachine,
    required this.toolsFor,
    required this.changed,
    required this.open,
  });

  /// The machines watched.
  final Machines machines;

  /// Where the window is.
  final ShellModel shell;

  /// The seconds between two reads on their own, read when the settings change; zero for never.
  final int Function() refreshSeconds;

  /// Runs a read so that no question of a forge is asked of the person.
  final Future<void> Function(Future<void> Function() reads) quietly;

  /// The person's identity, null in a window without one.
  final IdentityModel? Function() identity;

  /// Reads the organization again.
  final Future<void> Function() refreshOrganization;

  /// Asks each machine the organization's Machine Admins are connected to again.
  final VoidCallback askHostsAgain;

  /// Asks the forges' records of every machine again.
  final VoidCallback askForgeRecordsAgain;

  /// Asks the blocks to read again.
  final VoidCallback readBlocks;

  /// Reads the host identities this computer's vault keeps.
  final VoidCallback readIdentitiesHere;

  /// Reads the keys a host admin is offered again.
  final Future<void> Function() readHostAccessAgain;

  /// What is on the machine acted on, null while it is not watched yet.
  final FleetModel? Function() actedOn;

  /// The machine whose tools the window acts on now.
  final Machine Function() toolMachine;

  /// The tools of a machine, made on first use.
  final MachineTools Function(Machine machine) toolsFor;

  /// Redraws what shows the page's refresh count.
  final VoidCallback changed;

  /// Whether the window is still open.
  final bool Function() open;

  Timer? _refreshing;
  int _refreshingEvery = -1;

  /// How many times the organization's pages were asked to read again by hand: a page that reads it again follows it.
  int organizationPageRefresh = 0;

  /// Asks every machine again on its own, as often as the settings say; never when set to zero.
  void keepRefreshing() {
    final every = refreshSeconds();
    if (every == _refreshingEvery) return;
    _refreshingEvery = every;
    _refreshing?.cancel();
    _refreshing = every <= 0
        ? null
        : Timer.periodic(
            Duration(seconds: every),
            (_) => apart('refresh', () => unawaited(refreshAll(quietly: true)))(),
          );
  }

  /// Asks every answering machine again. Only the one open says so, and only when asked by hand.
  Future<void> refreshAll({bool quietly = false}) => quietly ? this.quietly(() => readAll(quietly: true)) : readAll();

  /// Reads everything the window shows again, in its order.
  Future<void> readAll({bool quietly = false}) {
    final who = identity();
    return WindowReadAll(machines).readAll(
      quietly: quietly,
      loadIdentity: shell.section == Section.organization && who != null && !who.busy ? who.load : null,
      refreshOrganization: refreshOrganization,
      organizationRead: () {
        // Each machine its Machine Admin is connected to is asked again, once, for every page that shows it.
        askHostsAgain();
        organizationPageRefresh++;
        changed();
      },
      askForgeRecordsAgain: askForgeRecordsAgain,
      readBlocks: readBlocks,
      readIdentitiesHere: readIdentitiesHere,
      readHostAccessAgain: readHostAccessAgain,
      actedOn: actedOn,
      readTheToolsVault: () async {
        final machine = toolMachine();
        final fleet = machines.watching(machine);
        if (fleet != null && fleet.reachability == Reachability.connected) {
          final tools = toolsFor(machine);
          await tools.run(() => tools.vault.lookAt(fleet.backend, machine.name));
        }
      },
      stillThere: open,
    );
  }

  /// Stops asking on its own.
  void dispose() => _refreshing?.cancel();
}
