import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:porelo_frontend/client.dart';

import '../fleet_model.dart';
import '../host_access.dart';
import '../host_runs.dart';
import '../notifications.dart';
import '../settings.dart';
import '../start_agents.dart';
import 'command.dart';
import 'work.dart';

/// What one project can be told to do, on its card and in the finder.
///
/// Judged for [project] itself, so a card that is not the selected one offers what is true of it. [waits] is why its
/// machine takes none of its repositories now, as while it waits for its token.
List<Command> projectCommands({
  required ProjectOnScreen? project,
  required FleetModel? fleet,
  Settings? settings,
  HostRuns? hostRuns,
  required Notifications notifications,
  required VoidCallback openTheGate,
  required VoidCallback openEgress,
  required VoidCallback prepareTheProject,
  required VoidCallback syncTheUpstream,
  required VoidCallback showTheBackups,
  required VoidCallback checkWorkCanStart,
  required VoidCallback removeWhatWasBuilt,
  required String? whyNoRemoval,
  VoidCallback? clearTheProject,
  VoidCallback? showTheMessages,
  VoidCallback? openItsForge,
  String? itsForgeIsMissing,
  VoidCallback? showTheDefault,
  VoidCallback? startTheAgents,
  String? waits,
}) {
  const nothing = 'no project selected';
  // default's settings are Porelo's own and fixed: nothing here changes what it may reach.
  final isDefault = project?.name == defaultProject;
  final noFile = project == null
      ? nothing
      : project.canBeActedOn
      ? null
      // Never called carried while its machine waits for the token for it.
      : project.project.carried
      ? waits ?? '${project.name} is carried by this machine and not taken here yet: starting work takes it'
      : '${project.name} is not on this machine';
  return <Command>[
    // The long-running agents of the project's repositories, each with the agent its project.yml names.
    Command(
      id: 'project.startAgents',
      label: 'Start an agent for each repository…',
      group: 'Project',
      home: Home.projectMenu,
      run: startTheAgents ?? () {},
      // A machine waiting for its token takes no repository, however the project stands.
      unavailable:
          waits ??
          (project?.project.carried == true
              ? (startTheAgents == null ? 'not offered here' : null)
              : noFile ?? (startTheAgents == null ? 'not offered here' : StartAgents.whyNot(project!.project))),
    ),
    Command(
      id: 'gate.open',
      label: 'Review what is waiting at the gate',
      group: 'Project',
      home: Home.projectMenu,
      shortcut: const SingleActivator(LogicalKeyboardKey.keyG, control: true),
      run: openTheGate,
      unavailable: noFile,
    ),
    Command(
      id: 'project.prepare',
      label: 'Build the environment for this project',
      group: 'Project',
      home: Home.projectMenu,
      run: prepareTheProject,
      // `Prepare` takes the project file, unlike removing what was built, which takes the name.
      unavailable: noFile,
    ),
    Command(
      id: 'project.sync',
      label: 'Ask the upstream how far behind this project is',
      group: 'Project',
      home: Home.projectMenu,
      submenu: 'Upstream and forge',
      run: syncTheUpstream,
      unavailable: project == null ? nothing : (project.project.carried ? noFile : null),
    ),
    // The tools for after a project is set up, kept out of the way of setting it up: its keys at
    // the forge, the machines it trusts, changes waiting at this machine, and stopping work here.
    Command(
      id: 'project.forge',
      label: 'Its machines and keys at its forge',
      group: 'Project',
      home: Home.projectMenu,
      submenu: 'Upstream and forge',
      run: openItsForge ?? () {},
      unavailable: project == null
          ? nothing
          : openItsForge == null
          ? 'not offered here'
          : itsForgeIsMissing,
    ),
    // The repositories worked on in the Default project: added by address or picked at a forge, and
    // taken out again once a project names them.
    Command(
      id: 'project.default',
      label: 'Repositories of the Default project',
      group: 'Project',
      home: project?.name == defaultProject ? Home.openedView : Home.projectMenu,
      submenu: 'Upstream and forge',
      run: showTheDefault ?? () {},
      unavailable: project == null
          ? nothing
          : showTheDefault == null
          ? 'not offered here'
          : project.name != defaultProject
          ? 'only the Default project holds such repositories'
          : null,
    ),
    // Only where there is a conversation: a project that names a peer on a transport of its own.
    Command(
      id: 'project.messages',
      label: 'Messages and the project’s room',
      group: 'Project',
      home: Home.projectMenu,
      submenu: 'Messages',
      run: showTheMessages ?? () {},
      unavailable: project == null
          ? nothing
          : showTheMessages == null
          ? 'not offered here'
          : project.project.messages == null
          ? '${project.name} has no conversation: none of its peers is reached through a transport of its own'
          : null,
    ),
    Command(
      id: 'notifications.mute',
      label: project != null && notifications.mutedFor(project.name)
          ? 'Tell me about ${project.name} again'
          : 'Stop telling me about this project',
      group: 'Project',
      home: Home.projectMenu,
      submenu: 'Messages',
      run: () => notifications.setMuted(project!.name, muted: !notifications.mutedFor(project.name)),
      unavailable: project == null ? nothing : null,
    ),
    Command(
      id: 'egress.open',
      label: 'What this project may reach',
      group: 'Project',
      home: Home.projectMenu,
      submenu: 'Look',
      shortcut: const SingleActivator(LogicalKeyboardKey.keyE, control: true),
      run: openEgress,
      unavailable:
          noFile ??
          (isDefault
              ? 'default keeps Porelo’s own settings, which cannot be changed'
              : project!.project.securityClass == 'offline'
              // An offline project declares no egress at all, and the daemon refuses it.
              ? 'an offline project declares no egress at all'
              : null),
    ),
    Command(
      id: 'project.backups',
      label: 'Show what has been backed up here',
      group: 'Project',
      home: Home.projectMenu,
      submenu: 'Look',
      run: showTheBackups,
      unavailable: project == null ? nothing : (project.project.carried ? noFile : null),
    ),
    Command(
      id: 'work.check',
      // `Start(dryRun:)` reports what the project file opens and returns; it is no rehearsal.
      label: 'Show what this project would open, creating nothing',
      group: 'Project',
      home: Home.projectMenu,
      submenu: 'Look',
      run: checkWorkCanStart,
      unavailable: notAnswering(fleet) ?? noFile,
    ),
    // Everything Porelo put on the machine and at the forge for the project, in one step (walk 8).
    Command(
      id: 'project.clear',
      label: 'Clear this project from the machine…',
      group: 'Project',
      home: Home.projectMenu,
      danger: true,
      run: clearTheProject ?? () {},
      unavailable: project == null
          ? nothing
          : project.project.carried
          ? noFile
          : clearTheProject == null
          ? 'not from here'
          : project.name == defaultProject
          ? 'the Default project is always there'
          : null,
    ),
    Command(
      id: 'project.delete',
      label: 'Remove this project',
      group: 'Project',
      home: Home.projectMenu,
      danger: true,
      run: removeWhatWasBuilt,
      // **Takes the name, not the file**, so a project whose file is gone can still be cleared.
      unavailable: project == null
          ? nothing
          : project.project.carried
          ? noFile
          : project.name == defaultProject
          ? 'the Default project is always there'
          : whyNoRemoval,
    ),
  ].map((command) => command.unless(notAnswering(fleet))).toList();
}

/// Opens server preparation from the Machines page.
Command prepareServerCommand({FutureOr<void> Function()? open, HostAccess? access}) => Command(
  id: 'host.prepare',
  hidden: access?.offersPreparing == false,
  label: 'Set up a machine…',
  group: 'Machines',
  home: Home.machineRow,
  run: () {
    if (access == null) throw const HostAccessRefused('The verified Machine Admins are unavailable.');
    unawaited(access.prepare(() async => open?.call()));
  },
  unavailable: access == null
      ? 'The verified Machine Admins are unavailable.'
      : access.unavailable() ?? (open == null ? 'server preparation is unavailable here' : null),
);
