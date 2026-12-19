import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/central_release.dart';
import '../../app/commands.dart';
import '../../app/fleet_model.dart';
import '../../app/host_progress.dart';
import '../../app/machines.dart';
import '../../app/organization_source.dart';
import '../../app/shell_model.dart';
import '../../app/start_work.dart';
import '../../app/templates.dart';
import '../machine_tree.dart';
import '../organization_token_words.dart';
import '../page_explanation.dart';
import '../page_words.dart';
import '../project_details_page.dart';
import '../shell_services.dart';

import 'package:porelo_frontend/client.dart';

import '../machine_view.dart';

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
    required this.startFromTemplate,
  });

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

  /// Opens the page of all of a project.
  final void Function(String project) openGeneralProject;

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

  /// Starts a recurring job.
  final Future<void> Function(Template job) startFromTemplate;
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
    required this.homeserverWords,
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

  /// Where a Matrix client here reaches a project's homeserver, or why it cannot; null where nobody joined.
  final String? Function(Machine machine, String project) homeserverWords;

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
    return ProjectDetailsPage(
      key: ValueKey('project ${machine.name}/${project.name}'),
      settings: services.settings,
      explanation: pageWords['project']!,
      machine: machine,
      machineState: !watched
          ? 'not read'
          : services.machines.watching(machine)?.reachability == Reachability.connected
          ? 'Connected'
          : services.machines.watching(machine)?.answered ?? false
          ? 'Not connected'
          : 'not read',
      project: project,
      commands: menu,
      onStart: () {
        ports.openPageProject(machine, project.name);
        unawaited(ports.startWork());
      },
      // The menu's own reason: both start the same work.
      startUnavailable: menu.where((each) => each.id == 'work.start').firstOrNull?.unavailable,
      onBack: () => services.shell.goTo(Section.projects),
      onMachine: () => ports.openPageMachine(machine),
      machinePath: from == null
          ? null
          : [
              ...ports.machineSectionPath(machine),
              if (from.machineSection case final section?) (label: section.label, go: () => ports.goTo(from)),
            ],
      onGeneralPage: from == null ? null : () => ports.openGeneralProject(project.name),
      machineNote: from == null || !(machine.hostCard != null && organization != null) ? null : notRead,
      highlight: highlight,
      onShown: services.shell.shown,
      details: ProjectHeader(
        project: project,
        muted: services.notifications.muted.contains(project.name),
        menu: menu,
        showTitle: false,
        onSync: (repository) {
          ports.openPageProject(machine, project.name);
          unawaited(ports.syncTheUpstream(repository: repository));
        },
        onBackups: (repository) {
          ports.openPageProject(machine, project.name);
          unawaited(ports.showTheBackups(repository: repository));
        },
        onOpens: (repository) {
          ports.openPageProject(machine, project.name);
          ports.checkWorkCanStart(repository: repository);
        },
        onReach: (repository) {
          ports.openPageProject(machine, project.name);
          unawaited(ports.openEgress(repository: repository));
        },
        onStart: (repository) {
          ports.openPageProject(machine, project.name);
          unawaited(ports.startWork(repository: repository));
        },
        homeserver: homeserverWords(machine, project.name),
        onTheMachine: from == null && waits == null
            ? null
            : heldOnTheMachine(
                machine,
                project,
                machines: services.machines,
                organization: organization,
                hostConnections: hostConnections,
                progress: shown ?? ports.heardFrom(machine),
                read: notRead == null || waits != null,
              ),
        waits: waits == null ? null : 'The machine $waits',
        waitsWhy: switch (organization?.view) {
          final view?
              when waitOn != null &&
                  (hostConnections?.asksForToken(machine.hostCard?.name ?? '', waitOn) ?? waitOn.waitsForToken) =>
            organizationTokenWords(view, machine.hostCard!.name, project: project.name),
          _ => null,
        },
        giveToken: ports.giveTokenFor(machine, project.name),
        bringToCentral: menu.where((each) => each.id == 'project.bringToCentral').firstOrNull,
        centralSaid: centralReleases.said(machine.name, project.name),
        storeCentralToken: menu.where((each) => each.id == 'project.storeCentralToken').firstOrNull,
        inDefault: project.name == defaultProject && watched ? ports.inDefaultOn(machine) : null,
        onTakeOut: project.name == defaultProject && watched
            ? (repository) => unawaited(ports.takeOutOfDefault(machine, repository))
            : null,
        takeOutUnavailable: !watched
            ? 'This machine is not connected.'
            : takingOutOfDefault.contains(machine.name)
            ? 'A repository is being taken out of default now.'
            : notAnswering(services.machines.watching(machine)),
        startUnavailable: !watched
            ? 'This machine is not connected.'
            : waitWhyNot ?? StartWork.whyNot(project.project) ?? notAnswering(services.machines.watching(machine)),
      ),
      jobs: [
        for (final job in services.templates.forProject(project.name))
          (
            words: '${job.name} ${job.agent} ${job.mode.name}',
            child: TemplateRow(
              job: job,
              highlighted: highlight == 'template.start/${job.project}/${job.name}',
              onShown: services.shell.shown,
              unavailable: watched && job.startable
                  ? waitWhyNot ?? notAnswering(services.machines.watching(machine))
                  : 'This job cannot start here${job.whyNot == null ? '' : ': ${job.whyNot}'}.',
              onPressed: () {
                ports.openPageProject(machine, project.name);
                unawaited(ports.startFromTemplate(job));
              },
            ),
          ),
      ],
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
