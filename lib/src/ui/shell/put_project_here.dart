import 'package:flutter/material.dart';

import '../../app/commands/command.dart';
import '../../app/commands/work.dart' show notWatchedYet;
import '../../app/machines.dart';
import '../../app/organization_source.dart';
import '../choice_field.dart';
import '../dialog_scroll.dart';
import '../machine_view.dart' show Highlight;
import '../organization_dialogs.dart';
import '../organization_token_words.dart';
import '../placing_project_dialog.dart';
import '../tokens.dart';

/// Puts a project of [organization] on [machine], or null where this person administers no such host: a machine no card
/// names, one whose organization is not read, or one of other Machine Admins.
///
/// [watched] says whether the machine's pages can be drawn now, and [run] is given the host's name on its card.
Command? putProjectHereCommand({
  required Machine machine,
  required Organization? organization,
  required bool Function() watched,
  required void Function(Organization organization, String host) run,
}) {
  final host = machine.hostCard?.name;
  final view = organization?.view;
  if (host == null || organization == null || view == null) return null;
  if (!hostsAdministeredBy(view).any((each) => each.name == host)) return null;
  return Command(
    id: 'projects.putOnThisMachine',
    label: 'Put a project on it…',
    group: machine.name,
    home: Home.machineProjects,
    unavailableNow: () => organization.busy
        ? 'Another change is still being asked for.'
        : watched()
        ? null
        : notWatchedYet,
    run: () => run(organization, host),
  );
}

/// Asks which project goes on [host], then goes on as the project's own page does, with [host] as the machine.
Future<void> putAProjectOnHost(
  BuildContext context, {
  required Organization organization,
  required String host,
  HostConnections? connections,
  GiveHostToken? onGiveToken,
}) async {
  final project = await showDialog<String>(
    context: context,
    builder: (_) => ProjectForMachineDialog(organization: organization, host: host, connections: connections),
  );
  if (project == null || !context.mounted) return;
  await putProjectOnAMachine(
    context,
    organization: organization,
    project: project,
    host: host,
    connections: connections,
    onGiveToken: onGiveToken,
  );
}

/// The button of *Put a project on it…*, with the reason in text while it cannot be pressed.
class PutProjectHereButton extends StatelessWidget {
  /// The button of what [command] answers now, marked where [highlight] names it.
  const PutProjectHereButton({required this.command, required this.organization, this.highlight, super.key});

  /// The command as it stands, or null where this person is offered none.
  final Command? Function() command;

  /// What the command is read from, where this computer reads an organization.
  final Organization? organization;

  /// The command the finder went to.
  final String? highlight;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([organization]),
    builder: (context, _) {
      final command = this.command();
      if (command == null) return const SizedBox.shrink();
      final reason = command.unavailable;
      return Padding(
        padding: const EdgeInsets.only(top: Space.small),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Highlight(
              active: highlight == command.id,
              child: OutlinedButton(
                key: Key(command.id),
                onPressed: reason == null ? command.run : null,
                child: Text(command.label),
              ),
            ),
            if (reason != null) Text(reason),
          ],
        ),
      );
    },
  );
}

/// Asks which of the organization's projects goes on one machine, and closes with its name.
class ProjectForMachineDialog extends StatefulWidget {
  /// Offers what [organization] has that no machine carries whole, and what waits on [host] as [connections] heard it.
  const ProjectForMachineDialog({required this.organization, required this.host, this.connections, super.key});

  /// Where the projects are read.
  final Organization organization;

  /// The machine's name on its card.
  final String host;

  /// What the machine said last of its projects, where this computer reaches any.
  final HostConnections? connections;

  @override
  State<ProjectForMachineDialog> createState() => _ProjectForMachineDialogState();
}

class _ProjectForMachineDialogState extends State<ProjectForMachineDialog> {
  String? _project;

  bool _waitsHere(OrganizationView view, String project) =>
      projectWaits(view, widget.connections, project).any((wait) => wait.host == widget.host);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.organization, widget.connections]),
    builder: (context, _) {
      final view = widget.organization.view;
      final projects = [
        for (final project in view?.projects ?? const <OrganizationProject>[])
          // One without its Git repository gives the machine nothing to fetch; one waiting here is followed again.
          if (!view!.saysNoRepository(project) && (!view.carriedWhole(project.name) || _waitsHere(view, project.name)))
            project.name,
      ];
      // A project put on a machine elsewhere while this is open is no longer chosen.
      final chosen = projects.contains(_project) ? _project : null;
      return AlertDialog(
        title: Text('Put a project on ${widget.host}'),
        content: SizedBox(
          width: Sizes.dialogSmall,
          child: DialogScroll(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (view == null)
                  const Text('The organization is not read now, so its projects are not known.')
                else if (projects.isEmpty)
                  Text(
                    view.projects.isEmpty
                        ? '${view.name} has no project yet.'
                        : 'No project is left to put on ${widget.host}: '
                              'every project of ${view.name} with a Git repository is on a machine already.',
                    key: const Key('machine-project-none'),
                  )
                else
                  ChoiceField<String>(
                    id: const Key('machine-project'),
                    label: 'Project',
                    helper: 'Those not wholly on a machine yet, or waiting on this one.',
                    value: chosen,
                    choices: [for (final name in projects) Choice(name, name, id: Key('machine-project $name'))],
                    onChanged: (project) => setState(() => _project = project),
                  ),
                if (view != null && view.stale)
                  Text(
                    'This is ${view.name} as Porelo kept it, not as checked just now. ${lastChecked(view.checkedAt)}',
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(projects.isEmpty ? 'Close' : 'Cancel')),
          if (projects.isNotEmpty)
            FilledButton(
              key: const Key('machine-project-go-on'),
              onPressed: chosen == null ? null : () => Navigator.of(context).pop(chosen),
              child: const Text('Go on'),
            ),
        ],
      );
    },
  );
}
