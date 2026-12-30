import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/central_release.dart';
import '../../app/commands.dart';
import '../../app/fleet_model.dart';
import '../../app/host_progress.dart';
import '../../app/machines.dart';
import '../../app/organization_source.dart';
import '../../app/project_getting.dart';
import '../../app/project_here.dart';
import '../../app/project_origin.dart';
import '../../app/shell_model.dart';
import '../../app/start_work.dart';
import '../machine_project_page.dart';
import 'put_project_here.dart' show isTheOrganizationsMachine;
import '../machine_tree.dart' hide isAWorkRepository, workRepositoriesOf;
import '../organization_token_words.dart';
import '../own_project_page.dart';
import '../page_explanation.dart';
import '../shell_services.dart';

import 'package:porelo_frontend/client.dart';

/// What the project's page asks of the frame: reading what the machine said, and the flows its buttons start.
class ProjectPagePorts {
  /// Everything the project's page reaches in the frame.
  const ProjectPagePorts({
    required this.asListedNow,
    required this.centralCommands,
    required this.waitOn,
    required this.heardFrom,
    required this.giveTokenFor,
    required this.inDefaultOn,
    required this.takeOutOfDefault,
    required this.machineSectionPath,
    required this.goTo,
    required this.openPageMachine,
    required this.openGeneralProject,
    required this.openPageProject,
    required this.syncTheUpstream,
    required this.showTheBackups,
    required this.checkWorkCanStart,
    required this.openEgress,
    required this.startWork,
    required this.tryAgain,
    required this.getting,
    required this.putHere,
  });

  /// Brings an organization's project to a person's own computer, or reads it there anew.
  final ProjectGetting getting;

  /// Asks a machine that does not answer again, and reads its projects anew.
  final Future<void> Function(Machine machine, FleetModel fleet) tryAgain;

  /// Asks to put one repository of a project on a machine.
  final Future<void> Function(Machine machine, String project, String repository) putHere;

  /// What the machine said, as its own list of projects reads now.
  final HostProgress? Function(Machine machine, HostProgress? said) asListedNow;

  /// The commands of the central forge for a project, as the host said.
  final List<Command> Function(Machine machine, ProjectOnScreen project, {required bool answering, HostProgress? heard})
  centralCommands;

  /// What the machine waits for before it takes a project, as it said last.
  final HostProjectProgress? Function(Machine machine, String project) waitOn;

  /// What the machine said last, null where it was not asked.
  final HostProgress? Function(Machine machine) heardFrom;

  /// The command that gives the token a project waits for.
  final Command? Function(Machine machine, String project) giveTokenFor;

  /// What `default` holds on a machine, null while it is read.
  final List<DefaultRepository>? Function(Machine machine) inDefaultOn;

  /// Takes a repository out of `default` on a machine.
  final Future<void> Function(Machine machine, String repository) takeOutOfDefault;

  /// The way back from a section of a machine.
  final List<LeafPathStep> Function(Machine machine) machineSectionPath;

  /// Goes to a place of the tree.
  final void Function(ShellPlace place) goTo;

  /// Opens a machine's page.
  final void Function(Machine machine) openPageMachine;

  /// Opens the page of all of a project listed on a machine.
  final void Function(Machine machine, ProjectOnScreen project) openGeneralProject;

  /// Opens a project's page on a machine, so what follows acts on it.
  final void Function(Machine machine, String project) openPageProject;

  /// Syncs a repository's upstream.
  final Future<void> Function({String? repository}) syncTheUpstream;

  /// Shows a repository's backups.
  final Future<void> Function({String? repository}) showTheBackups;

  /// Checks that work can start in a repository.
  final void Function({String? repository}) checkWorkCanStart;

  /// Opens what a repository may reach.
  final Future<void> Function({String? repository}) openEgress;

  /// Starts work in a repository, or in the project.
  final Future<void> Function({String? repository}) startWork;
}

/// One project's page on [machine]: under My projects, or, opened [from] the machine, what of it is on that machine,
/// with the host's [progress] where it was read and why not where [notRead] says.
class ProjectPage extends StatelessWidget {
  /// The page of [project] on [machine], with [commands] its menu.
  const ProjectPage({
    required this.machine,
    required this.project,
    required this.commands,
    required this.highlight,
    required this.services,
    required this.organization,
    required this.hostConnections,
    required this.centralReleases,
    required this.takingOutOfDefault,
    required this.ports,
    this.from,
    this.progress,
    this.notRead,
    super.key,
  });

  /// The machine whose part of the project is shown.
  final Machine machine;

  /// The project.
  final ProjectOnScreen project;

  /// The project's menu.
  final List<Command> commands;

  /// The command or row to highlight, in a guided walk.
  final String? highlight;

  /// What the frame renders and acts on.
  final ShellServices services;

  /// The organization this computer reads, where it reads one.
  final Organization? organization;

  /// This person's connections to the hosts, where there are any.
  final HostConnections? hostConnections;

  /// What the central forge was told about each project.
  final CentralReleases centralReleases;

  /// The machines a repository is being taken out of `default` on.
  final Set<String> takingOutOfDefault;

  /// What the page asks of the frame.
  final ProjectPagePorts ports;

  /// The machine place the page was opened from, where it was.
  final ShellPlace? from;

  /// What the host said, where it was read.
  final HostProgress? progress;

  /// Why the host's answer was not read, where it was not.
  final String? notRead;

  @override
  Widget build(BuildContext context) {
    final from = this.from;
    if (from == null) return _ownPage();
    var menu = commands;
    final watched = services.machines.all.contains(machine);
    final shown = ports.asListedNow(machine, progress);
    // The menu and the page's own button name what the same word of the host says is ahead.
    if (watched && shown != null) {
      final answering = services.machines.watching(machine)?.reachability == Reachability.connected;
      final central = {
        for (final each in ports.centralCommands(machine, project, answering: answering, heard: shown)) each.id: each,
      };
      menu = [for (final each in menu) central[each.id] ?? each];
    }
    // What the machine waits for, as it said last: on this page however it was opened, never read as carried.
    final waitOn = ports.waitOn(machine, project.name) ?? shown?.of(project.name);
    final waits = heardWaitingWords(
      hostConnections,
      machine.hostCard?.name ?? '',
      waitOn,
      organizationForgeName(organization?.view),
    );
    // Where the machine has taken some of it, each repository's row says whether work starts there.
    final waitWhyNot = waits == null || (waitOn?.taken.isNotEmpty ?? false)
        ? null
        : waitsWhyNot(host: machine.hostCard!.name, project: project.name, waits: waits);
    final view = organization?.view;
    final origin = projectOrigin(machine, project, organization);
    final now = origin == ProjectOrigin.organization ? organization?.addressOf(project.name)?.repositories : null;
    final said = notRead == null || waits != null ? (shown ?? ports.heardFrom(machine))?.of(project.name) : null;
    final fleet = watched ? services.machines.watching(machine) : null;
    final getsHere = switch (organization) {
      final read? when machine.isHere =>
        gettingHere(services.machines, read, project.name, missing: true)?.isEmpty ?? false,
      _ => false,
    };
    final here = projectHere(
      machine: machine,
      project: project,
      origin: origin,
      view: view,
      said: said,
      waits: waits != null,
      now: now,
    );
    return ListenableBuilder(
      listenable: ports.getting,
      builder: (context, _) => MachineProjectPage(
        key: ValueKey('project ${machine.name}/${project.name}'),
        machine: machine,
        fleet: fleet,
        project: project,
        origin: origin,
        organization: organization,
        settings: services.settings,
        path: [
          ...ports.machineSectionPath(machine),
          (label: MachineSection.projects.label, go: () => ports.goTo(from)),
        ],
        commands: menu,
        highlight: highlight,
        onShown: services.shell.shown,
        onWhole: () => ports.openGeneralProject(machine, project),
        onTryAgain: () => unawaited(ports.tryAgain(machine, fleet!)),
        here: here,
        readAgain: getsHere
            ? () => unawaited(ports.getting.get(machine, project.name, repositories: now ?? const []))
            : null,
        getRepository: getsHere
            ? (repository) => unawaited(
                ports.getting.get(machine, project.name, repositories: now ?? const [], requested: [repository]),
              )
            : null,
        requested: ports.getting.requested(machine, project.name),
        readingAgain: ports.getting.busy(machine, project.name),
        notReadAgain: ports.getting.refused(machine, project.name),
        came: ports.getting.came(machine, project.name),
        said: said,
        waits: waits,
        notRead: machine.hostCard != null && organization != null ? notRead : null,
        onTheMachine: heldOnTheMachine(
          machine,
          project,
          machines: services.machines,
          organization: organization,
          hostConnections: hostConnections,
          progress: shown ?? ports.heardFrom(machine),
          read: notRead == null || waits != null,
        ),
        waitsWhy:
            view != null &&
                waitOn != null &&
                (hostConnections?.asksForToken(machine.hostCard?.name ?? '', waitOn) ?? waitOn.waitsForToken)
            ? organizationTokenWords(view, machine.hostCard!.name, project: project.name)
            : null,
        giveToken: ports.giveTokenFor(machine, project.name),
        centralSaid: centralReleases.said(machine.name, project.name),
        inDefault: project.name == defaultProject && watched ? ports.inDefaultOn(machine) : null,
        onStartProject: () {
          ports.openPageProject(machine, project.name);
          unawaited(ports.startWork());
        },
        putHere: isTheOrganizationsMachine(machine, hostConnections)
            ? (repository) => unawaited(ports.putHere(machine, project.name, repository))
            : null,
        repositoryMenu: (repository, held) => _repositoryMenu(
          repository,
          held,
          fleet: fleet,
          menu: menu,
          giveToken: waits == null ? null : ports.giveTokenFor(machine, project.name),
          startUnavailable: !watched
              ? 'This machine is not connected.'
              : waitWhyNot ?? StartWork.whyNot(project.project) ?? notAnswering(fleet),
        ),
      ),
    );
  }

  /// What can be done with [repository] on the machine, as [held] says it stands there.
  List<Command> _repositoryMenu(
    Repository repository,
    OnTheMachine? held, {
    required FleetModel? fleet,
    required List<Command> menu,
    required Command? giveToken,
    required String? startUnavailable,
  }) {
    // Each act opens this machine's project first, so it acts on this one whatever is selected by then.
    void Function(String) on(FutureOr<void> Function(String repository) act) => (repository) {
      ports.openPageProject(machine, project.name);
      if (act(repository) case final Future<void> done) unawaited(done);
    };
    final carried = project.project.carried;
    final isDefault = project.name == defaultProject;
    return repositoryCommands(
      repository: repository,
      fleet: fleet,
      start: repositoryStartCommand(
        repository: repository.name,
        onStart: project.canStartWork || carried ? on((name) => ports.startWork(repository: name)) : null,
        unavailable: startUnavailable,
        carriedHere: repository.carriedHere,
        refused: held?.startRefused,
      ),
      bringToCentral: (held?.central?.ahead ?? false)
          ? menu.where((each) => each.id == 'project.bringToCentral').firstOrNull
          : null,
      giveToken: held?.carried == null ? giveToken : null,
      notHere: project.canBeActedOn
          ? null
          : carried
          ? '${project.name} is carried by this machine and not taken here yet: starting work takes it.'
          : project.canStartWork
          ? '${project.name} has no project file on this machine.'
          : null,
      onSync: project.canBeActedOn ? on((name) => ports.syncTheUpstream(repository: name)) : null,
      onBackups: project.canBeActedOn ? on((name) => ports.showTheBackups(repository: name)) : null,
      onOpens: project.canStartWork ? on((name) => ports.checkWorkCanStart(repository: name)) : null,
      onReach: project.canBeActedOn ? on((name) => ports.openEgress(repository: name)) : null,
      onTakeOut: isDefault ? (name) => unawaited(ports.takeOutOfDefault(machine, name)) : null,
      takeOutUnavailable: takingOutOfDefault.contains(machine.name)
          ? 'A repository is being taken out of default now.'
          : notAnswering(fleet),
    );
  }

  /// The page under My projects, which only a project of the person's own has.
  Widget _ownPage() {
    // Each act reselects the page's own project first: another may have been selected since.
    void Function(String repository) on(void Function(String repository) act) => (repository) {
      ports.openPageProject(machine, project.name);
      act(repository);
    };
    return OwnProjectPage(
      key: ValueKey('project ${machine.name}/${project.name}'),
      machine: machine,
      machines: services.machines,
      project: project,
      commands: commands,
      settings: services.settings,
      highlight: highlight,
      onShown: services.shell.shown,
      onBack: () => services.shell.goTo(Section.projects),
      onTryAgain: (fleet) => unawaited(ports.tryAgain(machine, fleet)),
      acts: (
        start: on((repository) => unawaited(ports.startWork(repository: repository))),
        sync: on((repository) => unawaited(ports.syncTheUpstream(repository: repository))),
        backups: on((repository) => unawaited(ports.showTheBackups(repository: repository))),
        opens: on((repository) => ports.checkWorkCanStart(repository: repository)),
        reach: on((repository) => unawaited(ports.openEgress(repository: repository))),
      ),
    );
  }
}

/// What [machine] holds of each repository of [project], by name: from what the host said where its card names it,
/// and from the machine's own list of work.
Map<String, OnTheMachine> heldOnTheMachine(
  Machine machine,
  ProjectOnScreen project, {
  required Machines machines,
  required Organization? organization,
  required HostConnections? hostConnections,
  required HostProgress? progress,
  required bool read,
}) {
  final fleet = machines.all.contains(machine) ? machines.watching(machine) : null;
  // A machine that does not answer now has its last list, which is no word on what runs there now.
  final tasks = fleet != null && fleet.listRead && fleet.reachability == Reachability.connected ? fleet.tasks : null;
  final p = project.project;
  final listed = <String, Repository>{
    for (final each in workRepositoriesOf(project.name, p.repositoryStates)) each.name: each,
  };
  final names = listed.keys.toSet();
  if (!(machine.hostCard != null && organization != null)) {
    return {
      for (final each in listed.values)
        each.name: (
          words: repositoryOnAMachine(project: project.name, listed: each, carried: p.carried, tasks: tasks),
          carried: each.carriedHere,
          startRefused: null,
          central: centralOnAMachine(each),
        ),
    };
  }
  final card = machine.hostCard!.name;
  final host = organization.view?.hosts.where((each) => each.name == card).firstOrNull;
  final carriedAlone = host?.repositories[project.name];
  final said = progress?.of(project.name);
  final forge = organizationForgeName(organization.view);
  // The same answer the page's head takes: a wait the token handed on answers is being taken.
  final taking = said != null && said.waitsForToken && !(hostConnections?.asksForToken(card, said) ?? true);
  return {
    for (final name in {
      ...names,
      for (final row in said?.repositories ?? const <HostRepositoryProgress>[]) row.repository,
      ...?carriedAlone,
    }.where((each) => isAWorkRepository(project.name, each)))
      name: (
        words: repositoryOnTheMachine(
          project: project.name,
          repository: name,
          progress: said,
          progressRead: read && progress != null,
          tasks: tasks,
          carriedAlone: carriedAlone,
          listed: listed[name],
          forge: forge,
          taking: taking,
        ),
        carried: carriedOnTheMachine(
          repository: name,
          progress: said,
          progressRead: read && progress != null,
          carriedAlone: carriedAlone,
          listed: listed[name],
          forge: forge,
          taking: taking,
        ),
        startRefused: startRefusedOnTheMachine(
          repository: name,
          progress: said,
          progressRead: read && progress != null,
          carriedAlone: carriedAlone,
          listed: listed[name],
          forge: forge,
          taking: taking,
        ),
        central: centralOnTheMachine(
          repository: name,
          progress: said,
          progressRead: read && progress != null,
          listed: listed[name],
        ),
      ),
  };
}
