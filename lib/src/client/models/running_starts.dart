import 'package:porelo_contracts_daemon/task_control.dart' as contract;

import 'start.dart';
import 'task_names.dart';

/// One start as its machine lists it, whoever began it: from the moment it was taken until its task stands, and where it
/// failed for as long as the machine keeps it.
class RunningStart {
  /// Constructor taking the fields as served.
  const RunningStart({
    required this.id,
    this.project = '',
    this.task = '',
    this.display = '',
    this.agent = '',
    this.mode = '',
    this.callerKey = '',
    this.container,
    this.startedAt = '',
    this.failed = false,
    this.step,
    this.done,
    this.of,
    this.progress = 0,
    this.secondsLeft,
    this.reason = '',
    this.detail = const [],
    this.refusal,
    this.parameters = const {},
  });

  /// Reads one from a reply. A state this build does not know is a start under way: only a failure has words.
  factory RunningStart.from(contract.RunningStart said) => RunningStart(
    id: said.id,
    project: said.project,
    task: said.task,
    display: said.display,
    agent: said.agent,
    mode: said.mode,
    callerKey: said.callerKey,
    container: switch (said.container) {
      '' => null,
      final container => container,
    },
    startedAt: said.startedAt,
    failed: said.state == contract.RunningStartState.failed,
    step: switch (said.step) {
      final step? => StartStep.from(step),
      null => null,
    },
    done: said.done,
    of: said.of,
    progress: said.progress.clamp(0, 1).toDouble(),
    secondsLeft: said.secondsLeft,
    reason: said.reason ?? '',
    detail: said.detail ?? const [],
    refusal: said.refusal?.name,
    parameters: said.refusal?.parameters ?? const {},
  );

  /// Names it to a stop, and never another start.
  final String id;

  /// The project, or empty for none.
  final String project;

  /// The task's name within the project.
  final String task;

  /// What a person calls the task.
  final String display;

  /// The agent; empty where none is settled yet.
  final String agent;

  /// `SHELL`, `AGENT` or `UNATTENDED`, as a task's.
  final String mode;

  /// The key its starter gave; empty for none.
  final String callerKey;

  /// The task's container, the name a task is listed by; null while there is none.
  final String? container;

  /// When it began, as the machine wrote it.
  final String startedAt;

  /// Whether it failed; else it is under way.
  final bool failed;

  /// The step it is at, on a failure the one that failed; null before the first.
  final StartStep? step;

  /// The repositories fetched and how many there are, only while they are fetched.
  final int? done, of;

  /// How much of it is really done, from 0 to 1.
  final double progress;

  /// About how many seconds are left; null where the machine measured none.
  final int? secondsLeft;

  /// The machine's word for why it failed; empty else.
  final String reason;

  /// The machine's lines on why it failed.
  final List<String> detail;

  /// The named refusal it ended with; null where it was none.
  final String? refusal;

  /// That refusal's parameters.
  final Map<String, Object?> parameters;

  /// What to call its task for a person, as `Task.shown` does once it is listed: what the machine says a client shows,
  /// else its name within the project, else its container's. **Never what a call takes.**
  String get shown => taskNameShown([display, task, container]);

  /// Whether [container] or, before there is one, the project and the task's name are those of a listed task.
  bool isOf({required String name, required String project, required String task}) =>
      container == null ? this.task.isNotEmpty && this.task == task && this.project == project : container == name;
}

/// What became of the stop of a start.
class StartStopped {
  /// Constructor taking the machine's word and its reason.
  const StartStopped(this.outcome, [this.detail = '']);

  /// The machine's word, one it may add to.
  final String outcome;

  /// Why it was not stopped, in the machine's words; empty otherwise.
  final String detail;

  /// Whether it was ended.
  bool get stopped => outcome == contract.StopStartOutcome.stopped;

  /// Whether it had ended by itself before.
  bool get over => outcome == contract.StopStartOutcome.alreadyOver;
}
