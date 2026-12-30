import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/commands.dart';
import '../app/organization_source.dart';
import 'organization_dialogs.dart';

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
