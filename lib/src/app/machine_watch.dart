import 'dart:async';

import 'package:flutter/foundation.dart' show Listenable, VoidCallback, mapEquals;

import '../telemetry/apart.dart';
import 'central_release.dart';
import 'daemon_life.dart';
import 'device_key.dart';
import 'fleet_model.dart';
import 'installation_commands.dart';
import 'installation_run.dart';
import 'machine_functions.dart';
import 'machine_tools.dart';
import 'machines.dart';
import 'organization_source.dart';
import 'shell_model.dart';
import 'vault_unlock.dart';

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
    required this.leaveMachines,
    required this.changed,
    required this.afterTheFrame,
    required this.daemonLife,
    required this.goToHealth,
    required this.notWatchedYet,
    required this.unlock,
    required this.open,
    this.startEntry,
    this.pauses = const [Duration(seconds: 1), Duration(seconds: 2), Duration(seconds: 4), Duration(seconds: 8)],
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

  /// Starts the installation's entry; null for a real process, so a test runs none.
  final StartEntry? startEntry;

  /// How long is waited before each new try of an installation still to be read after a run, while its machine is
  /// connected, and of a machine's first check that got no answer; after the last, the problem stands.
  final List<Duration> pauses;

  /// The tools of each machine, made on first use.
  final tools = <Machine, MachineTools>{};

  /// The machine the tools were last prepared for, null before the first look.
  Machine? observed;

  String? _treeTool;
  Map<String, DateTime?> _listsRead = const {};
  bool? _identitiesReadFor;
  VoidCallback? _readingOnceWatched;

  /// The fleet each machine was last seen connected with, by the machine's name.
  final _connected = <String, FleetModel>{};

  /// How often each machine became connected, by its name: a follow begun on an earlier connection broke off with it.
  final _connections = <String, int>{};

  /// The wait for the next try of an installation still to be read after a run, by the machine's name.
  final _waits = <String, Timer>{};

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
      _waits.remove(machine.name)?.cancel();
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
    _seeConnections();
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
      final view = current?.view;
      // A kept state, or one a change or a newer read may already have passed, cannot tell that a project is gone.
      final checked = view != null && !view.stale && !current!.reading && !current.busy;
      shell.checkOrganization(name, projects: checked ? {for (final each in view.projects) each.name} : null);
    }
  }

  /// Follows the window's place: pages left forget what they were opened from, and a machine's section newly shown is
  /// read once the frame is drawn.
  void followTreeTool() {
    final place = shell.place;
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
  Future<void> readMachineSection(Machine machine, MachineSection section) => _read(machine, section);

  Future<void> _read(Machine machine, MachineSection section, {bool followsAgain = true}) async {
    if (!open() || !machines.all.contains(machine)) return;
    final fleet = machines.watching(machine);
    if (fleet == null) {
      readOnceWatched(machine, section);
      return;
    }
    final of = toolsFor(machine);
    await fleet.untilAsked();
    if (!stillWatching(machine, of) || fleet.reachability != Reachability.connected) return;
    if (!hasSection(fleet, section)) return;
    var asked = true;
    await of.run(() async {
      switch (section) {
        case MachineSection.credentials:
          // One answer for the whole page: it is slow on a small machine, and the vault is given what the credentials read.
          await Future.wait([
            of.vault.lookAtDevices(fleet.backend, machine.name),
            of.connections.lookAt(fleet.backend, machine.name).then((read) => asked = read),
          ]);
        case MachineSection.agents:
          // At once: the agents are each started to say what they are, and the providers need not wait for that.
          await Future.wait([
            of.inventory.load(fleet.backend),
            if (hasPart(fleet, MachinePart.providers)) of.authentication.look(fleet.backend),
          ]);
        case MachineSection.health:
          await of.readiness.look(fleet.backend);
        case MachineSection.installation:
          await of.installation.look(fleet.backend);
          // A read that a run's own end asked for follows nothing, or a follow that breaks at once would never end.
          if (followsAgain && stillWatching(machine, of)) _followKeptRun(machine, of);
        case MachineSection.tasks:
        case MachineSection.projects:
        case MachineSection.managing:
        case MachineSection.console:
          break;
      }
    });
    if (!stillWatching(machine, of)) return;
    final read = switch (section) {
      MachineSection.credentials =>
        asked && of.connections.problem == null && of.vault.state != null && of.vault.problem == null,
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
      () => InstallationRun(
        way,
        start: startEntry,
        keep: (run) => unawaited(machines.settings.keepInstallationRun(machine.name, run)),
      ),
    );
  }

  /// Reads [action]'s plan on [machine]; nothing runs before the person's yes.
  Future<void> planInstallation(Machine machine, InstallationAction action) async {
    final run = installationRunOf(machine);
    // A run that may still go on says itself why nothing else is asked.
    if (run == null || run.busy || run.mayGoOn) return;
    // The kind decides whether a person is named and a set-up asked about, so nothing is asked while it is not known.
    final kind = toolsFor(machine).installation.said?.kind;
    if (kind == null) return run.cannot('What is installed on ${machine.name} is not read. Read it again first.');
    await run.plan(action, kind: kind);
  }

  /// Starts the planned change on [machine], with [password] for a host, and reads the installation again at its end.
  Future<void> goInstallation(Machine machine, String? password) async {
    final run = installationRunOf(machine);
    if (run == null) return;
    final of = toolsFor(machine);
    final on = _connections[machine.name];
    if (await run.go(password: password)) await _afterFollowing(machine, of, on);
  }

  /// What comes after a run on [machine] was followed from its connection [on] to where it ended or broke off: one that
  /// broke off with a connection that was replaced meanwhile is followed again on the new one, as nothing else would;
  /// else the installation is read.
  Future<void> _afterFollowing(Machine machine, MachineTools of, int? on) async {
    if (!stillWatching(machine, of)) return;
    if ((of.installation.run?.mayGoOn ?? false) &&
        _connected.containsKey(machine.name) &&
        on != _connections[machine.name]) {
      return _followKeptRun(machine, of);
    }
    await _readAfterARun(machine, of);
  }

  /// Reads the installation a run on [machine] changed: now, or once the machine is connected again.
  Future<void> _readAfterARun(Machine machine, MachineTools of) async {
    if (!stillWatching(machine, of)) return;
    of.installation.changedByARun();
    await _readWhatIsAwaited(machine, of);
  }

  /// Reads the installation still awaited after a run. Where the connection was lost for that read alone, nothing else
  /// tells when it can be made, so it is tried again after each of [pauses]; [tried] counts those tries.
  Future<void> _readWhatIsAwaited(Machine machine, MachineTools of, {int tried = 0}) async {
    _waits.remove(machine.name)?.cancel();
    if (!stillWatching(machine, of) || !of.installation.awaited) return;
    if (machines.watching(machine)?.reachability != Reachability.connected) return;
    await _read(machine, MachineSection.installation, followsAgain: false);
    if (!stillWatching(machine, of) || !of.installation.awaited || of.installation.busy) return;
    // A lost machine is read once it is connected again.
    if (machines.watching(machine)?.reachability != Reachability.connected) return;
    if (tried >= pauses.length) return of.installation.givesUpWaiting();
    _waits.remove(machine.name)?.cancel();
    _waits[machine.name] = Timer(
      pauses[tried],
      apart('installation', () => unawaited(_readWhatIsAwaited(machine, of, tried: tried + 1))),
    );
  }

  /// Sees which machines became connected since the last change: there a run lost sight of is followed again, and an
  /// installation still to be read after a run is read.
  void _seeConnections() {
    _connected.removeWhere((name, _) => !machines.all.any((each) => each.name == name));
    for (final machine in machines.all) {
      final fleet = machines.watching(machine);
      if (fleet == null || fleet.reachability != Reachability.connected) {
        _connected.remove(machine.name);
        _waits.remove(machine.name)?.cancel();
        continue;
      }
      if (identical(_connected[machine.name], fleet)) continue;
      _connected[machine.name] = fleet;
      _connections.update(machine.name, (count) => count + 1, ifAbsent: () => 1);
      final of = tools[machine];
      if (of == null || !open()) continue;
      if (of.installation.run?.phase == InstallationRunPhase.broken) _followKeptRun(machine, of);
      unawaited(_readWhatIsAwaited(machine, of));
    }
  }

  /// Follows the run kept for [machine], one a restart of the window left or one lost sight of, and reads the
  /// installation again at its end.
  void _followKeptRun(Machine machine, MachineTools of) {
    final kept = machines.settings.installationRun(machine.name);
    if (kept == null) return;
    final run = installationRunOf(machine);
    if (run == null) return;
    if (run.phase != InstallationRunPhase.idle && run.phase != InstallationRunPhase.broken) return;
    final on = _connections[machine.name];
    unawaited(run.follow(kept).then((_) => _afterFollowing(machine, of, on)));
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
    final page = ShellPlace(Section.machine, machine: machine).key;
    return daemonLife().checkFirstTime(
      machine,
      tools: of,
      windowHere: open,
      // Nobody is taken away from a page they opened before the machine answered.
      stillThere: () => stillWatching(machine, of) && machines.current == machine && shell.place.key == page,
      pauses: pauses,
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

  /// Ends the wait for a machine to be watched, and every wait for another try.
  void dispose() {
    stopReadingOnceWatched();
    for (final wait in _waits.values) {
      wait.cancel();
    }
    _waits.clear();
  }
}
