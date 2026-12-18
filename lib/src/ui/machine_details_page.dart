import 'dart:async';

import 'package:flutter/material.dart';

import '../app/commands.dart';
import '../app/machines.dart';
import '../app/fleet_model.dart';
import '../app/organization_source.dart';
import 'organization_dialogs.dart';
import 'projects_page.dart';

/// Takes each repository of [project] that [host] carries alone off it, offered to its Machine Admin; none where the
/// host carries the project whole, which is taken off on the project's own page.
List<Command> takeRepositoriesOffCommands(
  BuildContext context, {
  required Organization? organization,
  required String? host,
  required String project,
}) {
  final view = organization?.view;
  final card = view?.hosts.where((each) => each.name == host).firstOrNull;
  if (organization == null || view == null || card == null) return const [];
  if (!view.holdsRoles || !card.admins.contains(view.me)) return const [];
  return [
    for (final repository in card.repositories[project] ?? const <String>[])
      Command(
        id: 'organization.takeOffRepository/$project/$repository',
        label: 'Take $repository off this machine…',
        group: 'Organization',
        home: Home.projectRow,
        danger: true,
        run: () => unawaited(
          showDialog<void>(
            context: context,
            builder: (_) =>
                takeProjectOffTheMachine(organization, project: project, machine: card.name, repository: repository),
          ),
        ),
      ),
  ];
}

/// The rows of the projects [machine] itself lists, from its last answer: each project's name and its row. [takeOff]
/// takes something of a project off the machine, after everything else its menu offers.
List<({String name, Widget row})> machineProjectRows({
  required Machine machine,
  required Machines machines,
  required void Function(String project) onProject,
  required List<Command> Function(ProjectOnScreen project) projectCommands,
  String? Function(ProjectOnScreen project)? waits,
  List<Command> Function(ProjectOnScreen project)? takeOff,
}) => [
  for (final project in projectsOnMachine(machines, machine))
    (
      name: project.name,
      row: projectListRow(
        machine: machine,
        project: project,
        machines: machines,
        onOpen: () => onProject(project.name),
        commands: [...projectCommands(project), ...?takeOff?.call(project)],
        waits: waits?.call(project),
      ),
    ),
];
