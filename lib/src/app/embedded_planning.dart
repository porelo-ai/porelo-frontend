import 'package:porelo_planning/porelo_planning.dart';

import 'machines.dart';
import 'window_task_starts.dart';
import 'window_task_reports.dart';

/// Where the window's planning place reads its boards, and how a start of story work it confirms reaches them.
class EmbeddedPlanning {
  /// Takes the providers of planning, how a start reaches a machine, and where a started task runs.
  const EmbeddedPlanning(
    this.client, {
    required this.startTask,
    this.startOffered,
    this.startedOn = _nowhere,
    this.reports,
    this.starts,
  });

  /// The providers of planning, one per machine that serves it.
  final PlanningClient client;

  /// How a task of story work is started.
  final PlanningStartTask startTask;

  /// How a task the planner offers without a press is started: listed among the operations, never opened over what the
  /// person does; absent where such offers are not started.
  final PlanningStartTask? startOffered;

  /// The machine a task [startTask] started for a project runs on, by its container, or null where it does not know.
  final Machine? Function(String project, String container) startedOn;

  /// How the tasks [startTask] started are reported, followed and stopped, absent where nothing reports them.
  final WindowTaskReports? reports;

  /// The window's start of the planner's orders, where the window asks the person through it.
  final WindowTaskStarts? starts;

  static Machine? _nowhere(String project, String container) => null;
}
