import 'dart:async';

import 'package:flutter/foundation.dart' show Listenable, VoidCallback, mapEquals;

import 'central_release.dart';
import 'daemon_life.dart';
import 'device_key.dart';
import 'desk.dart';
import 'fleet_model.dart';
import 'installation_commands.dart';
import 'installation_run.dart';
import 'machine_tools.dart';
import 'machines.dart';
import 'organization_source.dart';
import 'shell_model.dart';
import 'vault_unlock.dart';
import 'wsl.dart';

/// What the window keeps of the machines it watches: the tools of each, made on first use and released once the machine
/// is forgotten, the section of a machine read when its place is shown, and what follows a change of the machines, of
/// the place or of the organization. The state lives here, across calls, and goes with [dispose].
class MachineWatch {
  /// Constructor taking the machines watched and the window's place, and the window's ways to find the device's key
  /// store, to redraw, to forget what its pages kept of a machine, to leave what was opened from a place, to read this
  /// computer's host identities, to find the organization and the host connections, and whether the window is still
  /// open.
  MachineWatch({
    required this.machines,
    required this.shell,
    required this.keys,
    required this.homeserversChanged,
    required this.centralReleases,
    required this.leaveSignIns,
    required this.forgetPages,
    required this.sectionReadAt,
    required this.identitiesHere,
    required this.readIdentitiesHere,
    required this.hostConnections,
    required this.organization,
    required this.dropOriginsNotOf,
    required this.leaveProjects,
    required this.leaveMachines,
    required this.changed,
    required this.afterTheFrame,
    required this.daemonLife,
    required this.goToHealth,
    required this.notWatchedYet,
    required this.unlock,
    required this.open,
  });

  /// The machines watched.
  final Machines machines;

  /// Where the window is.
  final ShellModel shell;

  /// The key store the tools of a machine share, read when a machine's tools are made.
  final DeviceKeyStore Function() keys;

  /// Redraws what shows what a machine's tools observe.
  final VoidCallback homeserversChanged;

  /// The pushes brought to central from a project's page, kept for the machines watched.
  final CentralReleases centralReleases;

  /// Takes the sign-ins offered for machines no longer watched out of the window.
  final VoidCallback leaveSignIns;

  /// Forgets what the pages of the window kept of a machine no longer watched.
  final void Function(Machine machine) forgetPages;

  /// When each machine's section was last read, by its place's key: what a page says it was read at.
  final Map<String, DateTime> sectionReadAt;

  /// The host identities this computer's vault keeps, null while not read.
  final List<String>? Function() identitiesHere;

  /// Reads the host identities this computer's vault keeps.
  final Future<void> Function() readIdentitiesHere;

  /// The connections of the hosts, null in a window without them.
  final HostConnections? Function() hostConnections;

  /// The organization this computer reads, null in a window without one.
  final Organization? Function() organization;

  /// Forgets what a detail page was opened from where it is not the one named organization.
  final void Function(String? name) dropOriginsNotOf;

  /// Forgets the project page open under *Projects* and what it was opened from.
  final VoidCallback leaveProjects;

  /// Forgets the host page open under *Machines* and what it was opened from.
  final VoidCallback leaveMachines;

  /// Redraws what shows when a section was read.
  final VoidCallback changed;

  /// Runs its argument after the frame being drawn.
  final void Function(void Function() run) afterTheFrame;

  /// The life of the daemons of the machines watched, made anew for each use.
  final DaemonLife Function() daemonLife;

  /// Goes to the health section of the machine shown.
  final VoidCallback goToHealth;

  /// Says a machine is not watched yet, so nothing was done on it.
  final void Function(Machine machine) notWatchedYet;

  /// Opens the vault of a machine in a terminal there.
  final Future<void> Function(Machine machine) unlock;

  /// Whether the window is still open.
  final bool Function() open;

  /// The tools of each machine, made on first use.
  final tools = <Machine, MachineTools>{};

  /// The machine the tools were last prepared for, null before the first look.
  Machine? observed;

  String? _treeTool;
  Map<String, DateTime?> _listsRead = const {};
  bool? _identitiesReadFor;
  VoidCallback? _readingOnceWatched;

  static List<Listenable> _modelsOf(MachineTools of) => [
    of.vault,
    of.vault.devices,
    of.connections,
    of.inventory,
    of.authentication,
    of.readiness,
  ];

  /// The tools of [machine], made on first use.
  MachineTools toolsFor(Machine machine) => tools.putIfAbsent(machine, () {
    final made = MachineTools(keys());
    if (machine.isThisComputer) made.vault.addListener(() => thisVaultChanged(made));
    for (final model in _modelsOf(made)) {
      model.addListener(homeserversChanged);
    }
    return made;
  });

  /// Whether the window is open, [machine] is still listed and [of] are still its tools.
  bool stillWatching(Machine machine, MachineTools of) =>
      open() && machines.all.contains(machine) && identical(tools[machine], of);

  /// Stops listening to [of] and lets them go once their pending actions are done.
  void release(MachineTools of) {
    for (final model in _modelsOf(of)) {
      model.removeListener(homeserversChanged);
    }
    of.dispose();
  }

  /// Lets go of the tools, and of what the pages kept, for every machine no longer watched.
  void dropForgottenTools() {
    final watched = machines.all.toSet();
    for (final machine in tools.keys.toList()) {
      if (watched.contains(machine)) continue;
      release(tools.remove(machine)!);
      forgetPages(machine);
      for (final section in MachineSection.values) {
        final key = ShellPlace(Section.machine, machine: machine, machineSection: section).key;
        sectionReadAt.remove(key);
        if (_treeTool == key) _treeTool = null;
      }
    }
  }

  /// What follows a change of the machines: the tools and sign-ins of those forgotten go, and the one acted on has its
  /// connections prepared once it is another.
  void machineChanged() {
    dropForgottenTools();
    tellListsReadAnew();
    // A push of a machine no longer watched has nobody to say its answer to.
    centralReleases.forget(keep: {for (final each in machines.all) each.name});
    leaveSignIns();
    final machine = machines.current;
    if (observed == machine) return;
    observed = machine;
    toolsFor(machine).connections.prepareFor(machine.name);
  }

  /// Tells the organization's pages, which follow the connections, that a card's machine read its projects anew: what
  /// they show of the token reads that list too.
  void tellListsReadAnew() {
    final connections = hostConnections();
    if (connections == null) return;
    final now = {
      for (final each in machines.all)
        if (each.hostCard != null) each.name: machines.watching(each)?.projectsReadAt,
    };
    if (mapEquals(now, _listsRead)) return;
    _listsRead = now;
    connections.listedAnew();
  }

  /// Follows the organization the model loaded: what a detail page was opened from is forgotten where it is another
  /// organization's, and the place checks that it is the organization's.
  void checkOrganizationPlace() {
    final current = organization();
    if (current == null || current.view != null || current.noOrganization) {
      final name = current?.view?.name;
      dropOriginsNotOf(name);
      shell.checkOrganization(name);
    }
  }

  /// Follows the window's place: pages left forget what they were opened from, and a machine's section newly shown is
  /// read once the frame is drawn.
  void followTreeTool() {
    final place = shell.place;
    if (place.section != Section.projects) leaveProjects();
    if (place.section != Section.machines && place.section != Section.machine) leaveMachines();
    if (_treeTool == place.key) return;
    _treeTool = place.key;
    final section = place.machineSection;
    final machine = place.machine;
    if (section == null || machine == null || !machines.all.contains(machine)) return;
    afterTheFrame(() {
      if (open() && shell.place.key == place.key) {
        unawaited(readMachineSection(machine, section));
      }
    });
  }

  /// Reads [section] of [machine] through its tools, once it is watched, and notes when it was read.
  Future<void> readMachineSection(Machine machine, MachineSection section) async {
    if (!open() || !machines.all.contains(machine)) return;
    final fleet = machines.watching(machine);
    if (fleet == null) {
      readOnceWatched(machine, section);
      return;
    }
    final of = toolsFor(machine);
    await fleet.untilAsked();
    if (!stillWatching(machine, of) || fleet.reachability != Reachability.connected) return;
    await of.run(() async {
      switch (section) {
        case MachineSection.vault:
        case MachineSection.managing:
          await of.vault.lookAt(fleet.backend, machine.name);
        case MachineSection.credentials:
          await of.connections.lookAt(fleet.backend, machine.name);
        case MachineSection.agents:
          await of.inventory.load(fleet.backend);
          if (stillWatching(machine, of)) await of.authentication.look(fleet.backend);
        case MachineSection.health:
          await of.readiness.look(fleet.backend);
        case MachineSection.installation:
          await of.installation.look(fleet.backend);
          _followKeptRun(machine, of);
        case MachineSection.tasks:
        case MachineSection.projects:
        case MachineSection.console:
          break;
      }
    });
    if (!stillWatching(machine, of)) return;
    final read = switch (section) {
      MachineSection.vault || MachineSection.managing => of.vault.state != null && of.vault.problem == null,
      MachineSection.credentials => of.connections.problem == null,
      MachineSection.agents => of.inventory.asked && of.inventory.problem == null && of.authentication.problem == null,
      MachineSection.health => of.readiness.health != null && of.readiness.problem == null,
      MachineSection.installation => of.installation.said != null && of.installation.problem == null,
      _ => false,
    };
    if (open() && read) {
      sectionReadAt[ShellPlace(Section.machine, machine: machine, machineSection: section).key] = DateTime.now();
      changed();
    }
  }

  /// The run of [machine]'s installation entry, made where none is yet; null where nothing here reaches the entry.
  InstallationRun? installationRunOf(Machine machine) {
    final way = EntryWay.to(machine);
    if (way == null || !machines.all.contains(machine)) return null;
    return toolsFor(machine).installation.runOr(
      () => InstallationRun(way, keep: (run) => unawaited(machines.settings.keepInstallationRun(machine.name, run))),
    );
  }

  /// Reads [action]'s plan on [machine]; nothing runs before the person's yes.
  Future<void> planInstallation(Machine machine, InstallationAction action) async {
    final run = installationRunOf(machine);
    if (run == null || run.busy) return;
    var asked = action;
    if (asked is FullInstallation && asked.person.isEmpty) {
      final person = await _personOn(machine);
      // The machine may have gone, or another change been asked, while its login was read.
      if (!open() || installationRunOf(machine) != run || run.busy) return;
      if (person == null) {
        return run.cannot('Which login works on ${machine.name} could not be read.');
      }
      asked = FullInstallation(person);
    }
    await run.plan(asked);
  }

  /// Starts the planned change on [machine], with [password] for a host, and reads the installation again at its end.
  Future<void> goInstallation(Machine machine, String? password) async {
    final run = installationRunOf(machine);
    if (run == null) return;
    await run.go(password: password);
    if (open()) await readMachineSection(machine, MachineSection.installation);
  }

  /// Follows the run a restart of the window left going on [machine], and reads the installation again at its end.
  void _followKeptRun(Machine machine, MachineTools of) {
    final kept = machines.settings.installationRun(machine.name);
    if (kept == null) return;
    final run = installationRunOf(machine);
    if (run == null || run.phase != InstallationRunPhase.idle) return;
    unawaited(
      run.follow(kept).then((_) {
        if (open() && stillWatching(machine, of)) unawaited(readMachineSection(machine, MachineSection.installation));
      }),
    );
  }

  /// The login of the person who works on [machine]: this computer's own, or the WSL distribution's default one.
  Future<String?> _personOn(Machine machine) async {
    if (machine.kind != 'wsl') return desk.environment['USER'];
    final said = await Wsl.runWslExe(Wsl.runIn(machine.distribution, const ['id', '-un']).skip(1).toList());
    final login = decodeWsl(said.printed).trim();
    return said.code == 0 && RegExp(r'^[a-z_][a-z0-9_-]{0,31}$').hasMatch(login) ? login : null;
  }

  /// Waits for a section asked of [machine] while it is listed and not watched yet, and reads it once the machine is
  /// watched, if the person is still there; another such wait takes its place.
  void readOnceWatched(Machine machine, MachineSection section) {
    final place = shell.place.key;
    stopReadingOnceWatched();
    late final VoidCallback again;
    again = () {
      final listed = machines.all.where((each) => each.name == machine.name).firstOrNull;
      if (!open() || listed == null || shell.place.key != place) return stopReadingOnceWatched();
      if (machines.watching(listed) == null) return;
      stopReadingOnceWatched();
      unawaited(readMachineSection(listed, section));
    };
    _readingOnceWatched = again;
    machines.addListener(again);
  }

  /// Ends the wait for a machine to be watched, if one is on.
  void stopReadingOnceWatched() {
    if (_readingOnceWatched case final again?) machines.removeListener(again);
    _readingOnceWatched = null;
  }

  /// Asks [machine] what it can run, and takes the page only where it has something to say.
  Future<void> checkFirstTime(Machine machine) {
    final of = toolsFor(machine);
    return daemonLife().checkFirstTime(
      machine,
      tools: of,
      windowHere: open,
      stillWatching: () => stillWatching(machine, of),
      goToHealth: goToHealth,
      notWatchedYet: notWatchedYet,
    );
  }

  /// What opens the vault [machine]'s read of its pull requests found shut, then asks for them again: a host's vault by
  /// Core's unlock over its connection, raised again where it is down, any other machine's in its terminal. Null where
  /// nothing here can open it.
  VoidCallback? openVaultForPullRequests(Machine machine) {
    if (machine.hostCard == null && unlockCommandFor(machine) == null) return null;
    return () => unawaited(() async {
      if (machine.hostCard != null) {
        await machines.tunnels.raiseFor(machine);
      } else {
        await unlock(machine);
      }
      if (open()) machines.watching(machine)?.pullRequests.askAgain();
    }());
  }

  /// Reads the kept host identities again whenever this computer's vault opens or shuts, wherever that was done: what
  /// it keeps can be said only while it is open. A read that failed is tried again at the next look at the vault.
  void thisVaultChanged(MachineTools of) {
    final state = of.vault.state;
    if (!open() || state == null) return;
    final failed = state.readable && identitiesHere() == null;
    if (_identitiesReadFor == state.readable && !failed) return;
    _identitiesReadFor = state.readable;
    unawaited(readIdentitiesHere());
  }

  /// Ends the wait for a machine to be watched.
  void dispose() => stopReadingOnceWatched();
}
