import 'package:flutter/foundation.dart';

/// A start of a task as its machine lists it, whoever began it, from its first second until its task stands.
@immutable
class BlockStart {
  /// Takes what the machine lists.
  const BlockStart({
    required this.id,
    required this.project,
    this.task = '',
    this.display = '',
    this.agent = '',
    this.callerKey = '',
    this.container,
    this.startedAt,
    this.failed = false,
    this.step,
    this.done,
    this.of,
    this.progress = 0,
    this.secondsLeft,
    this.reason = '',
    this.detail = '',
    this.refusal,
    this.parameters = const {},
  });

  /// Names this start on its machine, and never another one.
  final String id;

  /// The project.
  final String project;

  /// The task's name within the project; empty while the machine has not named it.
  final String task;

  /// What the machine calls the task for a person; empty where it says nothing.
  final String display;

  /// The agent it starts.
  final String agent;

  /// The key its starter gave; empty where none was given.
  final String callerKey;

  /// The task's container, or null before there is one.
  final String? container;

  /// When it began, or null where the machine does not say.
  final DateTime? startedAt;

  /// Whether it failed or was refused; else it is under way.
  final bool failed;

  /// The step it is at, on a failure the one that failed; null before the first.
  final BlockStartStep? step;

  /// The repositories fetched, and how many there are; null while none are fetched.
  final int? done, of;

  /// How much of it is really done, from 0 to 1.
  final double progress;

  /// About how long it still takes, or null where the machine has nothing to measure it by.
  final int? secondsLeft;

  /// The machine's word for why it failed, never shown to a person; empty where it gave none.
  final String reason;

  /// The machine's own lines on the failure; empty where it gave none.
  final String detail;

  /// The name of the refusal it ended with, for `BlockHost.refusedStartWords`; null where it was none.
  final String? refusal;

  /// That refusal's parameters.
  final Map<String, Object?> parameters;
}

/// One step of a start, in the machine's words.
@immutable
class BlockStartStep {
  /// Takes the step.
  const BlockStartStep(this.name, {this.text = '', this.waitingOn = '', this.cause = ''});

  /// Its name, such as `CHECKOUT`.
  final String name;

  /// The machine's sentence for it.
  final String text;

  /// What it waits on, or empty.
  final String waitingOn;

  /// Why it failed, or empty.
  final String cause;
}

/// A start a block holds back or was refused, of which its machine knows nothing.
@immutable
class BlockHeldStart {
  /// Takes the work's title, and either what it waits for or the refusal it ended with.
  const BlockHeldStart({
    required this.project,
    required this.title,
    this.agent = '',
    this.agentLabel,
    this.callerKey = '',
    this.waitsFor,
    this.signInNeeded = false,
    this.refusal,
    this.parameters = const {},
    this.detail,
  });

  /// The project.
  final String project;

  /// What the work is called, such as `billing #21`.
  final String title;

  /// The agent it would start, by the name a start names it.
  final String agent;

  /// What to call the agent, where the block knows it.
  final String? agentLabel;

  /// The key it starts with; empty where it has none. The machine's own start or task of that key takes its place.
  final String callerKey;

  /// What it waits for, in words that follow the agent's name, such as `waits for a free place`; null where refused.
  final String? waitsFor;

  /// Whether it waits for the person to sign [agent] in on the machine, and begins by itself after that.
  final bool signInNeeded;

  /// The refusal's name, for the window's words of it; null where it waits.
  final String? refusal;

  /// That refusal's parameters.
  final Map<String, Object?> parameters;

  /// The machine's own words on the refusal, where it gave any.
  final String? detail;
}

/// What [start] does now, for a person, as the window says it: `Getting the repositories`, with [readOnly]
/// `Getting the repositories, read only`, and what it waits on where it does. The files are prepared with a count only
/// where repositories the machine has already are brought up to date, so a count there says that. A step this build does
/// not know is said in the machine's words.
String startStepWords(BlockStart start, {bool readOnly = false}) {
  final step = start.step;
  final words = switch (step?.name) {
    'SOURCE' => 'Getting the project',
    'CHECKOUT' => 'Getting the repositories${readOnly ? ', read only' : ''}',
    'CHECKS' => 'Checking the project',
    'CREDENTIALS' => 'Checking the credentials',
    'WORKSPACE' when start.done != null && (start.of ?? 0) > 0 => 'Bringing the repositories up to date',
    'WORKSPACE' => 'Preparing the files',
    'CONVERSATION' => 'Joining the conversation',
    'IMAGE' => 'Preparing the image',
    'CONTAINER' => 'Making the container',
    'HELPERS' => 'Starting its helpers',
    'AGENT' => 'Starting the agent',
    _ => (step?.text ?? '').trim().isEmpty ? 'Starting' : step!.text.trim(),
  };
  // The machine reports the building of the image as a wait on the program that builds it.
  final waitingOn = step?.waitingOn ?? '';
  return waitingOn.isEmpty || waitingOn == 'podman build' ? words : '$words, waits on $waitingOn';
}

/// About how long [start] still takes, such as `about 2 minutes left`; null where the machine does not say.
String? startTimeLeftWords(BlockStart start) => switch (start.secondsLeft) {
  null => null,
  < 45 => 'less than a minute left',
  < 90 => 'about 1 minute left',
  final seconds => 'about ${(seconds / 60).round()} minutes left',
};
