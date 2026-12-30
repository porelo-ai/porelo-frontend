import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/host_runs.dart';
import '../../app/machines.dart';
import '../../app/organization_source.dart';
import '../../app/project_origin.dart';
import '../../app/project_getting.dart';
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

/// The organization's people, projects, hosts and owners.
class OrganizationPageView extends StatelessWidget {
  /// Constructor taking the organization read and the ports the page acts through.
  const OrganizationPageView({
    required this.organization,
    required this.place,
    required this.refresh,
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
    required this.openMachine,
    required this.showHostOnMachines,
    required this.getting,
    required this.startHere,
    super.key,
  });

  /// The organization read.
  final Organization organization;

  /// The place shown, which the page's way back and its hand-offs start from.
  final ShellPlace place;

  /// Counts the page's reads, so that a read again builds a project's page anew.
  final int refresh;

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

  /// Opens the page of a machine, which the person comes back from to a place.
  final void Function(Machine machine, ShellPlace from) openMachine;

  /// Shows a host that no machine's card names, on the machines page, which the person comes back from to a place.
  final void Function(String host, ShellPlace from) showHostOnMachines;

  /// Brings a project to this computer.
  final ProjectGetting getting;

  /// Starts work in a repository of a project on this computer.
  final void Function(String project, String repository) startHere;

  ShellPlace _projects([String? project]) => ShellPlace(
    Section.organization,
    organization: organization.view?.name ?? place.organization,
    organizationSection: OrganizationSection.projects,
    project: project,
  );

  List<LeafPathStep> get _path => [
    (label: 'Organizations', go: () => chooseTreePlace(const ShellPlace(Section.organizations), true)),
    (
      label: organization.view?.name ?? 'Organization',
      go: () => chooseTreePlace(
        ShellPlace(Section.organization, organization: organization.view?.name ?? 'Organization'),
        true,
      ),
    ),
  ];

  // The machines first: which of them are watched changes too, and each one watched is then followed.
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge(<Listenable?>[machines, organization, getting]),
    builder: (context, _) => ListenableBuilder(
      listenable: Listenable.merge(<Listenable?>[for (final machine in machines.all) machines.watching(machine)]),
      builder: (context, _) => _page(),
    ),
  );

  /// How [project] comes to this computer; null where that is not offered.
  GetProjectHere? _getHere(String project, {bool missing = false}) {
    final why = gettingHere(machines, organization, project, missing: missing);
    final machine = thisMachine(machines);
    if (why == null || machine == null) return null;
    return (
      whyNot: why.isEmpty ? null : why,
      busy: getting.busy(machine, project),
      refused: getting.refused(machine, project),
      came: getting.came(machine, project),
      requested: getting.requested(machine, project),
      get: ([missing = const []]) => unawaited(
        getting.get(
          machine,
          project,
          repositories: {...?organization.addressOf(project, ask: false)?.repositories, ...missing}.toList(),
          requested: missing,
        ),
      ),
    );
  }

  Widget _page() {
    final project = place.project;
    if (project == null) return _section();
    void back() => chooseTreePlace(_projects(), false);
    return OrganizationProjectPage(
      key: ValueKey((project, refresh)),
      organization: organization,
      project: project,
      machinesOf: (repository) => machinesWith(machines, organization, project, repository: repository),
      path: [..._path, (label: OrganizationSection.projects.label, go: back)],
      getHere: _getHere(project),
      getMissing: _getHere(project, missing: true),
      onStartHere: (repository) => startHere(project, repository),
      connections: connections,
      onGiveToken: onGiveToken,
      onBack: back,
      settings: settings,
      explanation: pageWords[OrganizationProjectPage.explanationId]!,
    );
  }

  Widget _section() => ListenableBuilder(
    listenable: hostRuns,
    builder: (context, _) => OrganizationPage(
      key: ValueKey('place ${place.key}'),
      section: place.organizationSection,
      refresh: refresh,
      path: _path,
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
      onProject: (name) => chooseTreePlace(_projects(name), false),
      machinesOf: (project) => machinesWith(machines, organization, project),
      getHere: _getHere,
      onHost: (host) {
        final machine = machines.all.where((machine) => machine.hostCard?.name == host).firstOrNull;
        if (machine != null) return openMachine(machine, place);
        showHostOnMachines(host, place);
      },
    ),
  );
}
