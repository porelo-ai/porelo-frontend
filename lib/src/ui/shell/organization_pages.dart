import 'package:material_ui/material_ui.dart';

import '../../app/commands/command.dart';
import '../../app/host_runs.dart';
import '../../app/identity.dart';
import '../../app/machines.dart';
import '../../app/organization_source.dart';
import '../../app/project_getting.dart';
import '../../app/settings.dart';
import '../../app/shell_model.dart';
import '../key_recovery_dialog.dart';
import '../placing_project_dialog.dart';
import 'organization_views.dart';

/// The pages of the organization this computer reads, with what they have in common: the machines, what they say, and
/// the ways to give a host a token, to prepare one and to open a machine's or a project's page. Where a page is
/// opened from, and the state that remembers it, stays with the window, which is given each page's `open` callbacks.
class OrganizationPages {
  /// Constructor taking what the pages draw and the ports they act through.
  const OrganizationPages({
    required this.settings,
    required this.machines,
    required this.identity,
    required this.connections,
    required this.hostRuns,
    required this.keys,
    required this.giveToken,
    required this.tokenBusy,
    required this.openPageMachine,
    required this.onPrepare,
    required this.preparing,
    required this.onProtocol,
    required this.prepareMachine,
    required this.takeOff,
    required this.chooseTreePlace,
    required this.getting,
    required this.startHere,
  });

  /// What the pages remember.
  final Settings settings;

  /// The machines watched.
  final Machines machines;

  /// This person's identity.
  final IdentityModel? identity;

  /// The connections to the organization's hosts, or null where this window reads none.
  final HostConnections? connections;

  /// The runs that prepare a server.
  final HostRuns hostRuns;

  /// A person's key commands, run through the terminal.
  final KeyCommands keys;

  /// Gives a host this person's token.
  final GiveHostToken giveToken;

  /// Why a host cannot be given the token now, or null.
  final String? Function(String host) tokenBusy;

  /// Opens the page of a machine, which the person comes back from to a place.
  final void Function(Machine machine, {ShellPlace? from}) openPageMachine;

  /// How a machine is prepared, read each time the page draws: null where this computer cannot, or not yet.
  final void Function(String host)? Function() onPrepare;

  /// The preparation of a host, if one runs.
  final HostPreparation? Function(String host) preparing;

  /// Opens the protocol of a preparation.
  final Future<void> Function(HostPreparation run) onProtocol;

  /// The command that prepares a machine, or null where none is offered.
  final Command? Function() prepareMachine;

  /// The command that takes a host off.
  final Command Function(OrganizationHost host) takeOff;

  /// Goes to a place of the tree.
  final void Function(ShellPlace place, bool opened) chooseTreePlace;

  /// Brings a project to this computer.
  final ProjectGetting getting;

  /// Starts work in a repository of a project on this computer.
  final void Function(String project, String repository) startHere;

  /// The organization's people, projects, hosts and owners, [place] being shown.
  Widget page(
    Organization organization, {
    required ShellPlace place,
    required int refresh,
    required void Function(String host, ShellPlace from) showHostOnMachines,
  }) => OrganizationPageView(
    organization: organization,
    place: place,
    refresh: refresh,
    settings: settings,
    identity: identity,
    connections: connections,
    machines: machines,
    hostRuns: hostRuns,
    keys: keys,
    onGiveToken: giveToken,
    tokenBusy: tokenBusy,
    onPrepare: onPrepare(),
    preparing: preparing,
    onProtocol: onProtocol,
    prepareMachine: prepareMachine,
    takeOff: takeOff,
    chooseTreePlace: chooseTreePlace,
    openMachine: (machine, from) => openPageMachine(machine, from: from),
    showHostOnMachines: showHostOnMachines,
    getting: getting,
    startHere: startHere,
  );
}
