import 'package:flutter/material.dart';
import 'package:porelo_frontend/client.dart';

import '../../app/commands/command.dart';
import '../../app/fleet_model.dart';
import '../../app/host_runs.dart';
import '../../app/identity.dart';
import '../../app/machines.dart';
import '../../app/notifications.dart';
import '../../app/organization_source.dart';
import '../../app/settings.dart';
import '../../app/shell_model.dart';
import '../key_recovery_dialog.dart';
import '../organization_project_pages.dart';
import '../page_explanation.dart';
import '../placing_project_dialog.dart';
import '../projects_page.dart';
import 'organization_views.dart';

/// The pages of the organization this computer reads, with what they have in common: the machines, what they say, and
/// the ways to give a host a token, to prepare one and to open a machine's or a project's page. Where a page is
/// opened from, and the state that remembers it, stays with the window, which is given each page's `open` callbacks.
class OrganizationPages {
  /// Constructor taking what the pages draw and the ports they act through.
  const OrganizationPages({
    required this.settings,
    required this.machines,
    required this.notifications,
    required this.attention,
    required this.identity,
    required this.connections,
    required this.hostRuns,
    required this.keys,
    required this.giveToken,
    required this.tokenBusy,
    required this.openPageProject,
    required this.openPageMachine,
    required this.pageProjectCommands,
    required this.waitWords,
    required this.onPrepare,
    required this.preparing,
    required this.onProtocol,
    required this.prepareMachine,
    required this.takeOff,
    required this.chooseTreePlace,
  });

  /// What the pages remember.
  final Settings settings;

  /// The machines watched.
  final Machines machines;

  /// What a person muted, which the machines' rows draw.
  final Notifications notifications;

  /// What needs a person, which changes the machines' rows.
  final Listenable attention;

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

  /// Opens a project on a machine that lists it.
  final void Function(Machine machine, String project) openPageProject;

  /// Opens the page of a machine, which the person comes back from to a place.
  final void Function(Machine machine, {ShellPlace? from}) openPageMachine;

  /// The commands of a project's row on a machine.
  final List<Command> Function(Machine machine, ProjectOnScreen project) pageProjectCommands;

  /// What a project's start waits for on a machine, or null.
  final String? Function(Machine machine, String project) waitWords;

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

  /// The machines' rows of *My projects* beside the organization's, drawn and opened as on a list without one.
  List<({String words, Widget child})> myMachineRows(OrganizationView view) => [
    for (final (:machine, :project) in myMachineProjects(view, machines))
      (
        words: '${project.name == defaultProject ? 'Default' : project.label} ${machine.name}',
        child: projectListRow(
          machine: machine,
          project: project,
          machines: machines,
          onOpen: () => openPageProject(machine, project.name),
          commands: pageProjectCommands(machine, project),
          muted: notifications.muted.contains(project.name),
          waits: waitWords(machine, project.name),
          local: project.name != defaultProject,
        ),
      ),
  ];

  /// A person's own projects, and one's page, read from [organization].
  Widget projects(
    Organization organization, {
    required String? project,
    required int refresh,
    required List<LeafPathStep> path,
    required void Function(String project) onProject,
    required void Function() onBack,
    required void Function(String host) showHostOnMachines,
  }) => OrganizationProjectsView(
    organization: organization,
    connections: connections,
    settings: settings,
    machines: machines,
    project: project,
    refresh: refresh,
    path: path,
    machinesChanged: Listenable.merge(<Listenable>[
      attention,
      notifications,
      for (final machine in machines.all) ?machines.watching(machine),
    ]),
    machineRows: myMachineRows,
    onGiveToken: giveToken,
    tokenBusy: tokenBusy,
    onProject: onProject,
    onBack: onBack,
    openProject: openPageProject,
    showHostOnMachines: showHostOnMachines,
  );

  /// The organization's people, projects, hosts and owners, [place] being shown.
  Widget page(
    Organization organization, {
    required ShellPlace place,
    required void Function(String project, ShellPlace from) openProject,
    required void Function(String host, ShellPlace from) showHostOnMachines,
  }) => OrganizationPageView(
    organization: organization,
    place: place,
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
    openProject: openProject,
    openMachine: (machine, from) => openPageMachine(machine, from: from),
    showHostOnMachines: showHostOnMachines,
  );
}
