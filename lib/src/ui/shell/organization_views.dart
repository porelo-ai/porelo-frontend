import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/host_runs.dart';
import '../../app/machines.dart';
import '../../app/organization_source.dart';
import '../../app/settings.dart';
import '../../app/shell_model.dart';
import '../key_recovery_dialog.dart';
import '../organization_page.dart';
import '../organization_project_pages.dart';
import '../page_explanation.dart';
import '../page_words.dart';
import '../placing_project_dialog.dart';
import '../../app/identity.dart';
import '../../app/commands/command.dart';

/// A person's own projects, and one project's page, read from the organization.
class OrganizationProjectsView extends StatelessWidget {
  /// Constructor taking the organization read, the project opened if any and the ports the pages act through.
  const OrganizationProjectsView({
    required this.organization,
    required this.connections,
    required this.settings,
    required this.machines,
    required this.project,
    required this.refresh,
    required this.path,
    required this.machinesChanged,
    required this.machineRows,
    required this.onGiveToken,
    required this.tokenBusy,
    required this.onProject,
    required this.onBack,
    required this.openProject,
    required this.showHostOnMachines,
    super.key,
  });

  /// The organization read.
  final Organization organization;

  /// The connections to its hosts, or null where this window reads none.
  final HostConnections? connections;

  /// What the page remembers.
  final Settings settings;

  /// The machines watched.
  final Machines machines;

  /// The project whose page is open, or null where the list shows.
  final String? project;

  /// Counts the page's reads, so that a read again builds the page anew.
  final int refresh;

  /// The way back from a project's page.
  final List<LeafPathStep> path;

  /// What changes the machines' rows.
  final Listenable machinesChanged;

  /// The machines' rows of *My projects*, drawn and opened as on a list without one.
  final List<({String words, Widget child})> Function(OrganizationView view) machineRows;

  /// Gives a host this person's token.
  final GiveHostToken onGiveToken;

  /// Why a host cannot be given the token now, or null.
  final String? Function(String host) tokenBusy;

  /// Opens a project's page.
  final void Function(String project) onProject;

  /// Goes back from a project's page.
  final VoidCallback onBack;

  /// Opens a project on a machine that lists it.
  final void Function(Machine machine, String project) openProject;

  /// Shows a host that no machine lists the project of, on the machines page.
  final void Function(String host) showHostOnMachines;

  @override
  Widget build(BuildContext context) {
    final selected = project;
    if (selected == null) {
      return OrganizationProjectsPage(
        organization: organization,
        connections: connections,
        onGiveToken: onGiveToken,
        tokenBusy: tokenBusy,
        onProject: onProject,
        onHost: (project, host) {
          final machine = machines.all
              .where((machine) => machine.hostCard?.name == host || machine.name == host)
              .firstOrNull;
          // A Porelo older than the carried row lists a project only after a first start there; its page says so.
          if (machine != null && (machines.watching(machine)?.projects.any((each) => each.name == project) ?? false)) {
            openProject(machine, project);
          } else {
            showHostOnMachines(host);
          }
        },
        machineRows: machineRows,
        machinesChanged: machinesChanged,
      );
    }
    return OrganizationProjectPage(
      key: ValueKey((selected, refresh)),
      organization: organization,
      project: selected,
      path: path,
      connections: connections,
      onGiveToken: onGiveToken,
      onBack: onBack,
      settings: settings,
      explanation: pageWords[OrganizationProjectPage.explanationId]!,
    );
  }
}

/// The organization's people, projects, hosts and owners.
class OrganizationPageView extends StatelessWidget {
  /// Constructor taking the organization read and the ports the page acts through.
  const OrganizationPageView({
    required this.organization,
    required this.place,
    required this.settings,
    required this.identity,
    required this.connections,
    required this.machines,
    required this.hostRuns,
    required this.keys,
    required this.onGiveToken,
    required this.tokenBusy,
    required this.onPrepare,
    required this.preparing,
    required this.onProtocol,
    required this.prepareMachine,
    required this.takeOff,
    required this.chooseTreePlace,
    required this.openProject,
    required this.openMachine,
    required this.showHostOnMachines,
    super.key,
  });

  /// The organization read.
  final Organization organization;

  /// The place shown, which the page's way back and its hand-offs start from.
  final ShellPlace place;

  /// What the page remembers.
  final Settings settings;

  /// This person's identity.
  final IdentityModel? identity;

  /// The connections to its hosts, or null where this window reads none.
  final HostConnections? connections;

  /// The machines watched.
  final Machines machines;

  /// The runs that prepare a server, read again as one starts and ends, so a machine's row says it runs.
  final HostRuns hostRuns;

  /// A person's key commands, run through the terminal.
  final KeyCommands keys;

  /// Gives a host this person's token.
  final GiveHostToken onGiveToken;

  /// Why a host cannot be given the token now, or null.
  final String? Function(String host) tokenBusy;

  /// Prepares a machine, or null where this computer cannot.
  final void Function(String host)? onPrepare;

  /// The preparation of a host, if one runs.
  final HostPreparation? Function(String host) preparing;

  /// Opens the protocol of a preparation.
  final Future<void> Function(HostPreparation run) onProtocol;

  /// The command that prepares a machine, or null where none is offered.
  final Command? Function() prepareMachine;

  /// The command that takes a host off, given where this computer holds the host's access.
  final Command Function(OrganizationHost host) takeOff;

  /// Goes to a place of the tree.
  final void Function(ShellPlace place, bool opened) chooseTreePlace;

  /// Opens a project's page, coming from a place.
  final void Function(String project, ShellPlace from) openProject;

  /// Opens the page of a machine, which the person comes back from to a place.
  final void Function(Machine machine, ShellPlace from) openMachine;

  /// Shows a host that no machine's card names, on the machines page, which the person comes back from to a place.
  final void Function(String host, ShellPlace from) showHostOnMachines;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: hostRuns,
    builder: (context, _) => OrganizationPage(
      key: ValueKey('place ${place.key}'),
      section: place.organizationSection,
      path: [
        (label: 'Organizations', go: () => chooseTreePlace(const ShellPlace(Section.organizations), true)),
        (
          label: organization.view?.name ?? 'Organization',
          go: () => chooseTreePlace(
            ShellPlace(Section.organization, organization: organization.view?.name ?? 'Organization'),
            true,
          ),
        ),
      ],
      settings: settings,
      organization: organization,
      identity: identity,
      connections: connections,
      onGiveToken: onGiveToken,
      tokenBusy: tokenBusy,
      onPrepare: onPrepare,
      preparing: preparing,
      onProtocol: (run) => unawaited(onProtocol(run)),
      prepareMachine: prepareMachine(),
      takeOff: hostRuns.hostAccess == null ? null : takeOff,
      keys: keys,
      onProject: (name) => openProject(name, place),
      onHost: (host) {
        final machine = machines.all.where((machine) => machine.hostCard?.name == host).firstOrNull;
        if (machine != null) return openMachine(machine, place);
        showHostOnMachines(host, place);
      },
    ),
  );
}
