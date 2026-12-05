import 'package:flutter/widgets.dart';

/// Runs the command with this id, whatever key, menu or finder asked for it.
class RunCommand extends Intent {
  /// Constructor taking the id of the command to run.
  const RunCommand(this.id);

  /// The id of the command to run.
  final String id;
}
