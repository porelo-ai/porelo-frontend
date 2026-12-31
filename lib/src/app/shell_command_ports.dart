import 'dart:async';

import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:porelo_frontend/client.dart';

import 'attention.dart';
import 'central_release.dart';
import 'commands.dart';
import 'fleet_backend.dart';
import 'fleet_model.dart';
import 'host_progress.dart' show HostProgress;
import 'host_runs.dart';
import 'machine_tools.dart';
import 'machines.dart';
import 'settings/host_up_record.dart';
import 'shell_model.dart';
import 'vault.dart';
import 'window_log.dart' show LogLevel;

/// The flows the window's commands call, each the shell's own member of that name, so that the commands are built
/// without the shell: a command's action forwards to one of these and nothing else.
class ShellCommandPorts {
  /// Constructor taking every flow, named as the shell's member it forwards to.
  const ShellCommandPorts({
    required this.machinePlaceOwner,
    required this.pageMachine,
    required this.blockCommands,
    required this.blockLogFiles,
    required this.blockLevelRefusals,
    required this.organizationFactsCommands,
    required this.putProjectHere,
    required this.chooseTreePlace,
    required this.openTheLog,
    required this.tellTheBlocksLevel,
    required this.waitWhyNot,
    required this.startTheRunAgain,
    required this.toolsFor,
    required this.vault,
    required this.refreshMachine,
    required this.unlockMachine,
    required this.unlockFor,
    required this.takeDown,
    required this.giveUpHost,
    required this.showRecoveryCode,
    required this.whyNoRecoveryCode,
    required this.runSetupAgain,
    required this.openHostRun,
    required this.openTheTakeDownDialog,
    required this.actOn,
    required this.openFinder,
    required this.checkWorkCanStart,
    required this.askToRemove,
    required this.askWhichLog,
    required this.openSession,
    required this.openView,
    required this.holdsView,
    required this.openWork,
    required this.recreate,
    required this.nameTheWork,
    required this.widenTheWork,
    required this.enforceOnTheWork,
    required this.narrowTheWork,
    required this.talkForTheWork,
    required this.roomOfTheWork,
    required this.tellTheWork,
    required this.handInTo,
    required this.takeBackFrom,
    required this.takeOutOf,
    required this.whyNotTakeOut,
    required this.refreshFromItsSource,
    required this.certifyAgain,
    required this.openTheGate,
    required this.openEgress,
    required this.removeWhatWasBuilt,
    required this.whyNoRemoval,
    required this.clearTheProject,
    required this.startTheAgents,
    required this.checkTheMachine,
    required this.startThenCheck,
    required this.showTheProviders,
    required this.prepareTheProject,
    required this.showTheForges,
    required this.showTheBackups,
    required this.syncTheUpstream,
    required this.startWork,
    required this.startInDefault,
    required this.openItsForge,
    required this.itsForgeIsMissing,
    required this.showTheDefault,
    required this.showAgents,
    required this.showTheVault,
    required this.showConnections,
    required this.showDestinations,
    required this.stopEverything,
    required this.stopEverywhere,
    required this.letItRunOn,
    required this.addAMachine,
    required this.openPrepare,
    required this.startTheDaemon,
    required this.stopTheDaemon,
    this.changeVm,
    required this.forget,
    required this.clearTheMachine,
    required this.showAbout,
    required this.refreshAll,
    required this.actOnTheVault,
    required this.askKeepResolved,
    required this.askReadyRelays,
    required this.addAUser,
    required this.addADrive,
    required this.makeTheVault,
    required this.notWatchedYet,
    required this.openPageProject,
    required this.giveTokenFor,
    required this.showTheWorkOf,
    required this.heardFrom,
    required this.onTheOrganizationsPage,
    required this.bringToCentral,
    required this.storeCentralToken,
  });

  /// The machine whose own page is open, where one is.
  final Machine? Function() machinePlaceOwner;

  /// The machine as the watched list has it, where it is on it.
  final Machine Function(Machine machine) pageMachine;

  /// The finder's commands of every block.
  final List<Command> Function() blockCommands;

  /// The log files of every block, with its name.
  final List<(String name, String path)> Function() blockLogFiles;

  /// What each block that keeps another log level than the one chosen says of it.
  final List<String> Function() blockLevelRefusals;

  /// The organization's facts' own commands.
  final List<Command> Function() organizationFactsCommands;

  /// What puts a project on a machine, or null where this person puts none on it.
  final Command? Function(Machine machine) putProjectHere;

  /// Goes to a place of the tree.
  final void Function(ShellPlace place, bool branch, {bool selectMachine}) chooseTreePlace;

  /// Opens a log and says what came of it.
  final Future<void> Function(String what, String? path) openTheLog;

  /// Tells every block the log level the person chose.
  final Future<void> Function(LogLevel level) tellTheBlocksLevel;

  /// Why work cannot start in a project on a machine while it waits, or null.
  final String? Function(Machine machine, String project) waitWhyNot;

  /// Starts an unattended task of a machine again as it stands, and opens its run.
  final void Function(Machine machine, Task task) startTheRunAgain;

  /// What a machine's tools are, made on first use.
  final MachineTools Function(Machine machine) toolsFor;

  /// The vault of the machine whose page is open, otherwise of the current one.
  final Vault Function() vault;

  /// Reads a machine again.
  final Future<void> Function(Machine machine) refreshMachine;

  /// Opens a machine's vault by its passphrase.
  final Future<void> Function(Machine machine) unlockMachine;

  /// The way to open a machine's vault here, or null where it cannot be.
  final VoidCallback? Function(Machine machine) unlockFor;

  /// Takes Porelo off a machine, after asking.
  final Future<void> Function(Machine machine) takeDown;

  /// Gives a host up for good.
  final Future<void> Function(String host) giveUpHost;

  /// Shows the code a lost host is set up again with.
  final Future<void> Function(String host) showRecoveryCode;

  /// Why the code of a host cannot be shown now, or null.
  final String? Function(String host) whyNoRecoveryCode;

  /// Asks, then runs a ready host's setup again.
  final Future<void> Function(Machine machine) runSetupAgain;

  /// Opens a host's setup run.
  final Future<void> Function(HostPreparation run) openHostRun;

  /// Opens the take-down dialog of a project's host, from its card where that is all that is kept.
  final Future<void> Function({required String project, HostUpRecord? fromTheCard}) openTheTakeDownDialog;

  /// Makes a tile's machine and work the ones being acted on.
  final void Function(Tile tile) actOn;

  /// Opens the command finder.
  final Future<void> Function() openFinder;

  /// Says why work cannot start, where it cannot.
  final void Function({String? repository}) checkWorkCanStart;

  /// Asks to remove a work.
  final Future<void> Function(Task task) askToRemove;

  /// Asks which log of a work to show.
  final Future<void> Function(Task task) askWhichLog;

  /// Opens a session of a work.
  final void Function(Task task, {Machine? on}) openSession;

  /// Opens the virtual screen of a work in the viewer.
  final void Function(Machine machine, Task task) openView;

  /// Whether this window holds a view of a work.
  final bool Function(Machine machine, Task task) holdsView;

  /// Opens the work's details.
  final void Function() openWork;

  /// Creates a work again.
  final Future<void> Function(Task task) recreate;

  /// Names a work.
  final Future<void> Function(Task task) nameTheWork;

  /// Widens the work being acted on.
  final Future<void> Function() widenTheWork;

  /// Enforces the work being acted on.
  final Future<void> Function() enforceOnTheWork;

  /// Narrows the work being acted on.
  final Future<void> Function() narrowTheWork;

  /// Talks for a work.
  final void Function(Task task) talkForTheWork;

  /// Opens the chat of a work's plan.
  final void Function(Task task) roomOfTheWork;

  /// Tells a work something.
  final Future<void> Function(Task task) tellTheWork;

  /// Hands a file in to a work.
  final Future<void> Function(Task task) handInTo;

  /// Takes a work's result back.
  final Future<void> Function(Task task) takeBackFrom;

  /// Downloads a file out of a work.
  final Future<void> Function(Task task) takeOutOf;

  /// Why no file of a work can be downloaded now, or null when one can.
  final String? Function(Task? task, FleetBackend? on) whyNotTakeOut;

  /// Refreshes a work from its source.
  final Future<void> Function(Task task) refreshFromItsSource;

  /// Certifies a work again.
  final Future<void> Function(Task task) certifyAgain;

  /// Opens the gate of a work, of the selected one where none is given.
  final Future<void> Function([Task? work]) openTheGate;

  /// Opens the project's egress.
  final Future<void> Function({String? repository}) openEgress;

  /// Removes what was built for the selected project.
  final Future<void> Function() removeWhatWasBuilt;

  /// Why a project's build cannot be removed on a machine, or null.
  final String? Function(Machine machine, String project) whyNoRemoval;

  /// Clears the selected project.
  final Future<void> Function() clearTheProject;

  /// Starts the agents of a project.
  final Future<void> Function(String name) startTheAgents;

  /// Checks a machine.
  final Future<void> Function({Machine? on}) checkTheMachine;

  /// Starts a machine's daemon, then checks it.
  final Future<void> Function({Machine? on}) startThenCheck;

  /// Shows a machine's providers.
  final Future<void> Function({Machine? on}) showTheProviders;

  /// Prepares the selected project.
  final Future<void> Function() prepareTheProject;

  /// Goes to the forges.
  final void Function() showTheForges;

  /// Shows the backups.
  final Future<void> Function({String? repository}) showTheBackups;

  /// Syncs the upstream.
  final Future<void> Function({String? repository}) syncTheUpstream;

  /// Starts work in the selected project.
  final Future<void> Function({String? repository}) startWork;

  /// Starts work in the default project.
  final Future<void> Function() startInDefault;

  /// Opens the forge of the selected project.
  final Future<void> Function() openItsForge;

  /// Why a project has no forge, or null.
  final String? Function([ProjectOnScreen? project]) itsForgeIsMissing;

  /// Shows the default project.
  final Future<void> Function() showTheDefault;

  /// Shows a machine's agents.
  final Future<void> Function({Machine? on}) showAgents;

  /// Shows a machine's vault.
  final Future<void> Function({Machine? on}) showTheVault;

  /// Shows a machine's connections.
  final Future<void> Function({Machine? on}) showConnections;

  /// Shows a machine's destinations.
  final void Function({Machine? on}) showDestinations;

  /// Stops everything on a machine.
  final Future<void> Function({Machine? on}) stopEverything;

  /// Stops everything on every machine.
  final Future<void> Function() stopEverywhere;

  /// Asks the person to lift the emergency stop's hold on a machine, the one being acted on where none is named.
  final Future<void> Function({Machine? on}) letItRunOn;

  /// Watches another machine.
  final Future<void> Function() addAMachine;

  /// Opens the server preparation, for a machine or again for a run.
  final Future<void> Function({String? machineName, HostPreparation? startingOver}) openPrepare;

  /// Starts a machine's daemon.
  final Future<bool> Function({Machine? on}) startTheDaemon;

  /// Stops a machine's daemon.
  final Future<void> Function({Machine? on}) stopTheDaemon;

  /// Opens the requested start or stop of this computer's VM; null where the window offers none.
  final void Function(Machine machine, bool start)? changeVm;

  /// Forgets a machine.
  final Future<void> Function({Machine? on}) forget;

  /// Clears a machine.
  final Future<void> Function({Machine? on}) clearTheMachine;

  /// Shows the about page.
  final void Function() showAbout;

  /// Reads every machine again.
  final Future<void> Function({bool quietly}) refreshAll;

  /// Does one act on a vault.
  final Future<void> Function(VaultAct act, {Machine? on}) actOnTheVault;

  /// Asks whether to keep what the vault resolved.
  final Future<void> Function() askKeepResolved;

  /// Asks how many connections wait ready for each service.
  final Future<void> Function() askReadyRelays;

  /// Adds a further user that runs work to a machine.
  final Future<void> Function(Machine machine) addAUser;

  /// Sets the person's encrypted drive up on a machine.
  final Future<void> Function(Machine machine) addADrive;

  /// Makes a machine's vault.
  final Future<void> Function({Machine? on}) makeTheVault;

  /// Says a machine is not watched yet, so nothing was done.
  final void Function([Machine? machine]) notWatchedYet;

  /// Opens a project's page on a machine.
  final void Function(Machine machine, String project, {bool onMachine}) openPageProject;

  /// The command to give a project's host the person's token, where it waits for one.
  final Command? Function(Machine machine, String project) giveTokenFor;

  /// Shows the work list searched for a project.
  final void Function(String project) showTheWorkOf;

  /// What a machine said last, where an organization's card names it.
  final HostProgress? Function(Machine machine) heardFrom;

  /// Whether a machine's page is its organization's page of it.
  final bool Function(Machine machine) onTheOrganizationsPage;

  /// Brings a project's finished main to central, after asking.
  final Future<void> Function(Machine machine, String project, List<AheadOfCentral> ahead) bringToCentral;

  /// Runs a command that stores a central token in a terminal on a machine, which the person sees.
  final void Function({
    required Machine machine,
    required String title,
    required String explanation,
    required List<String> command,
  })
  storeCentralToken;
}
