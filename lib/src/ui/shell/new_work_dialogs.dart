import 'package:flutter/material.dart';
import 'package:porelo_frontend/client.dart';

import '../../app/fleet_model.dart';
import '../../app/machines.dart';
import '../tokens.dart';

/// Asks on which of the machines that [answering] the new work should run.
Future<Machine?> askWhereNewWorkRuns(BuildContext context, List<Machine> answering) => showDialog<Machine>(
  context: context,
  builder: (context) => SimpleDialog(
    key: const Key('new-work-where'),
    title: const Text('Where should it run?'),
    children: <Widget>[
      for (final machine in answering)
        SimpleDialogOption(
          key: ValueKey<String>('new-work-on ${machine.name}'),
          onPressed: () => Navigator.of(context).pop(machine),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.tight),
            child: Text(machine.name),
          ),
        ),
    ],
  ),
);

/// Asks in which of [projects] on [where] the new work should run, `default` among them.
Future<String?> askWhichProjectNewWorkRunsIn(BuildContext context, Machine where, List<ProjectOnScreen> projects) =>
    showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        key: const Key('new-work-project'),
        title: Text('In which project, on ${where.name}?'),
        children: <Widget>[
          for (final project in projects)
            SimpleDialogOption(
              key: ValueKey<String>('new-work-in ${project.name}'),
              onPressed: () => Navigator.of(context).pop(project.name),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.tight),
                child: Text(project.label),
              ),
            ),
          SimpleDialogOption(
            key: const ValueKey<String>('new-work-in $defaultProject'),
            onPressed: () => Navigator.of(context).pop(defaultProject),
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: Space.tight),
              child: Text('Default'),
            ),
          ),
        ],
      ),
    );
