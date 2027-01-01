import 'dart:convert';

import 'package:porelo_host/porelo_host.dart' show quoteForAShell;

import '../client/models.dart';
import '../wire/daemon_exception.dart' show DaemonRefusal, Disconnected;
import 'start_refusals.dart' show refusalShown, startRefusalWords;

/// The source levels Porelo names; any other word, and none, is shown as unknown.
const trialSourceLevels = <String>{'E0', 'E1', 'I1', 'A'};

/// The risk classes Porelo names; any other word, and none, is shown as unknown.
const trialRiskClasses = <String>{'C0', 'C1', 'C2', 'C3'};

/// [push]'s source level as shown: the machine's word where it is one Porelo names, else `unknown`.
String trialSourceLevel(PendingPush push) =>
    trialSourceLevels.contains(push.sourceLevel) ? push.sourceLevel! : 'unknown';

/// [push]'s risk class as shown: the machine's word where it is one Porelo names, else `unknown`.
String trialRiskClass(PendingPush push) => trialRiskClasses.contains(push.riskClass) ? push.riskClass! : 'unknown';

/// The warning said before a trial of [push] starts, always: the strongest where its source level or risk class is
/// unknown, which is never taken as harmless, or is the least trusted source (`E0`) or the riskiest change (`C3`).
({bool strong, String words}) trialWarning(PendingPush push) {
  final level = trialSourceLevel(push);
  final risk = trialRiskClass(push);
  final why = <String>[
    if (level == 'unknown') 'the machine does not say how far its source is trusted',
    if (level == 'E0') 'its source is the least trusted (E0)',
    if (risk == 'unknown') 'the machine does not say how risky the change is',
    if (risk == 'C3') 'it is of the riskiest class (C3)',
  ];
  if (why.isNotEmpty) return (strong: true, words: 'Treat it as untrusted code: ${why.join(', and ')}.');
  return (strong: false, words: "It is the agent's work, not reviewed yet: run it only in this container.");
}

/// Whether [commit] is a full commit id, of 40 digits or of 64 in a repository with SHA-256 ids: the only one a trial
/// is pinned to and a push is dropped for, since a short one can be met by another commit.
bool isFullCommit(String? commit) => commit != null && RegExp(r'^([0-9a-f]{40}|[0-9a-f]{64})$').hasMatch(commit);

/// The start of a trial of [push] in [project], pinned to [commit], the one the review read: no agent, no right, and
/// the window waits only until its container stands. [repository] names the repository the gate was asked about.
List<String> trialStart(String project, PendingPush push, String commit, {String? repository}) {
  if (!isFullCommit(commit)) throw ArgumentError.value(commit, 'commit', 'not a full commit id');
  return <String>[
    'porelo',
    'task',
    'start',
    // Its option, never the positional, which names the task; joined, so a name starting with `-` stays a value.
    '--project=$project',
    if (repository != null && repository.isNotEmpty) ...<String>['-r', repository],
    '--place',
    'push:${push.name}@$commit',
    '--no-agent',
    '--detach',
    '--json',
  ];
}

/// The place the machine is asked about before [trialStart]: [push] pinned to [commit], as the start's own option names
/// it, so without a repository.
RunPlace trialPlace(PendingPush push, String commit) {
  if (!isFullCommit(commit)) throw ArgumentError.value(commit, 'commit', 'not a full commit id');
  return RunPlace(gatePush: (repository: null, name: push.name), gatePushCommit: commit);
}

/// The attach to a trial task, which gives its shell: it has no agent, and no option is needed for that.
List<String> trialAttach(String task) => <String>['porelo', 'task', 'attach', task];

/// [command] as one line for the trial's shell, each argument quoted so the shell reads it back as that one argument
/// whatever it holds; typed without a line end, so the person runs it.
String trialLine(List<String> command) => command.map(quoteForAShell).join(' ');

/// Reads a trial command as typed into its field, one argument per line: never split as a shell line would be, so
/// a space, a quote or a `;` stays inside its argument. Empty lines are left out.
List<String> trialCommandFrom(String text) => text
    .split('\n')
    .map((line) => line.endsWith('\r') ? line.substring(0, line.length - 1) : line)
    .where((line) => line.isNotEmpty)
    .toList();

/// Why [command] is not kept or typed, in words, or null where it can be: an argument holding a control character
/// (C0, DEL or C1) would act on the shell's line as a key even inside its quotes, such as one that erases the line or
/// one that runs it.
String? trialCommandRefused(List<String> command) {
  for (final (place, argument) in command.indexed) {
    for (final rune in argument.runes) {
      if (rune <= 0x1f || rune == 0x7f || (rune >= 0x80 && rune <= 0x9f)) {
        final code = rune.toRadixString(16).toUpperCase().padLeft(4, '0');
        return 'Argument ${place + 1} holds a control character (U+$code), which the shell would take as a key: '
            'nothing is kept or typed.';
      }
    }
  }
  return null;
}

/// A trial container standing for a push: on [machine], of [project], for the push [push] (its id) named [pushName]
/// in [repository], the task [task] holding [commit].
class PushTrial {
  /// Constructor taking every part.
  PushTrial({
    required this.machine,
    required this.project,
    required this.push,
    required this.pushName,
    this.repository,
    required this.task,
    required this.commit,
    this.usable = true,
  });

  /// The machine's name.
  final String machine;

  /// The project's name.
  final String project;

  /// The push's id, as the gate tells pushes apart.
  final String push;

  /// The push's name at the gate, which its place names.
  final String pushName;

  /// The repository it waits in; null for the project's own.
  final String? repository;

  /// The task, as its start named it.
  final String task;

  /// The commit it holds.
  final String commit;

  /// Whether its shell may be opened: false for one whose start did not answer as asked, which is only stopped.
  final bool usable;

  /// Whether the person's command was handed to its shell already: it is typed on the first attach alone.
  bool typed = false;
}

/// The trial task in [tasks]: a no-agent task of [project] whose place is the push [push] (in [repository]) at
/// [commit], named [task] where given; null where none is, so nothing is taken by its name alone.
Task? trialTaskIn(
  List<Task> tasks, {
  required String project,
  required String push,
  required String commit,
  String? repository,
  String? task,
}) => tasks.where((each) {
  final place = each.place;
  return each.project == project &&
      each.noAgent &&
      place?.gatePush?.name == push &&
      place?.gatePush?.repository == (repository == null || repository.isEmpty ? null : repository) &&
      place?.gatePushCommit == commit &&
      (task == null || each.name == task || each.task == task);
}).firstOrNull;

/// Asks the machine whether a trial would start, until [abandoned] completes.
typedef AskWhetherATrialCanStart = Future<Readiness> Function(Future<void> abandoned);

/// What the person answered to a trial: the command to keep, and whether the push moved since its review, so that
/// nothing starts.
typedef TrialAsked = ({List<String> command, bool moved});

/// What the machine said to whether a trial's start would work.
sealed class TrialCheck {
  const TrialCheck();
}

/// The start would work.
class TrialCanStart extends TrialCheck {
  /// Constructor.
  const TrialCanStart();
}

/// The push moved since its review was read.
class TrialCheckMoved extends TrialCheck {
  /// Constructor.
  const TrialCheckMoved();
}

/// Nothing is to be started, for what [words] say.
class TrialHeld extends TrialCheck {
  /// Constructor taking why, in words, and the cause where there is one beside them.
  const TrialHeld(this.words, {this.cause = ''});

  /// What stands in the way, in words.
  final String words;

  /// What kept the machine from answering; empty where it answered or nothing said it.
  final String cause;
}

/// Reads what came of asking [machine] whether a trial can start: its [Readiness], or the error in its place. Only an
/// answer that work can start is a yes; no answer, and one that cannot be read, holds the start as a refusal does.
TrialCheck readTrialCheck(Object came, {required String machine}) => switch (came) {
  Readiness(ready: true) => const TrialCanStart(),
  // This dialog has no button for it, so it names the place that has one.
  Readiness(outcome: StartOutcome(name: 'SETTINGS_NOT_ALLOWED')) => TrialHeld(
    _nothingStarted(
      'The repository\'s porelo.yml sets what this machine has not allowed yet. Read and allow it in Start work.',
    ),
  ),
  final Readiness answer => TrialHeld(_nothingStarted(answer.whatToDo)),
  DaemonRefusal(name: 'PlaceUnreadable', parameters: {'reason': 'MovedSinceReview'}) => const TrialCheckMoved(),
  // Not the words of a refused start, which speak of a review and a pull request.
  DaemonRefusal(name: 'PlaceUnreadable', parameters: {'detail': final String detail}) when detail.trim().isNotEmpty =>
    TrialHeld(_nothingStarted(detail)),
  final DaemonRefusal refusal => TrialHeld(refusalShown(startRefusalWords(refusal, machine: machine))),
  Disconnected(:final reasonWords) => TrialHeld(_notSaid, cause: _sentence(reasonWords)),
  _ => TrialHeld(_notSaid, cause: _sentence('$came')),
};

const _notSaid = 'The machine did not say whether work can start. Ask it again.';

String _nothingStarted(String why) => 'Nothing was started. ${refusalShown(why)}';

String _sentence(String words) {
  final said = refusalShown(words);
  if (said.isEmpty) return '';
  return '${said[0].toUpperCase()}${said.substring(1)}${said.endsWith('.') ? '' : '.'}';
}

/// What came of a trial's start.
sealed class TrialStart {
  const TrialStart();
}

/// Its container stands, pinned to the reviewed commit, without an agent.
class TrialStarted extends TrialStart {
  /// Constructor taking the task's name.
  const TrialStarted(this.task);

  /// The task, as its start named it, which the attach and the stop take.
  final String task;
}

/// The push moved since its review was read: nothing was made.
class TrialMoved extends TrialStart {
  /// Constructor.
  const TrialMoved();
}

/// Something stands that is not what was asked for: only stopping it is offered.
class TrialRefused extends TrialStart {
  /// Constructor taking why, in words, and the task and the commit where its answer named them.
  const TrialRefused(this.words, {this.task, this.commit});

  /// Why it is not used, in words.
  final String words;

  /// The task the answer named, which can be stopped and removed; null where it named none.
  final String? task;

  /// The commit the answer said the task holds; null where it named none.
  final String? commit;
}

/// The start failed or said nothing that can be read; what it printed is in its terminal.
class TrialFailed extends TrialStart {
  /// Constructor taking why, in words.
  const TrialFailed(this.words);

  /// Why, in words.
  final String words;
}

/// The refusal of a place that moved since its review, by its whole name on a line the start printed.
final _moved = RegExp(r'(^|\s)PlaceUnreadable: MovedSinceReview(\s|$|\()', multiLine: true);

/// Whether a line the start printed is the refusal of a push that moved after the start pinned it, as the JSON object
/// it writes to standard error once it took its task away again.
bool _movedAfterThePin(String line) {
  final trimmed = line.trim();
  if (!trimmed.startsWith('{')) return false;
  try {
    return switch (jsonDecode(trimmed)) {
      {'refused': 'PlaceUnreadable', 'reason': 'MovedSinceReview'} => true,
      _ => false,
    };
  } on FormatException {
    return false;
  }
}

/// Reads what the start ended with: its [code] and all its terminal [said], against the [reviewed] commit.
///
/// The terminal mixes standard error into standard output, so the answer is taken only where exactly one JSON
/// object stands among its lines, as the last of them. Only exit 0 with an answer naming the reviewed commit, a shell
/// and no agent is a start; a move, at the start's check or after its pin, is exit 69 with the refusal's name as the
/// start prints it, in words or as its JSON object.
TrialStart readTrialStart({required int? code, required String said, required String reviewed}) {
  if (code == 69 && (_moved.hasMatch(said) || said.split('\n').any(_movedAfterThePin))) return const TrialMoved();
  if (code == 64) {
    return const TrialFailed('The machine refused these start options together, so nothing was made.');
  }
  if (code != 0) {
    return TrialFailed(
      code == null
          ? 'The start ended without saying how.'
          : 'The start ended with $code. What it said is in its terminal.',
    );
  }
  final lines = said.split('\n').map((line) => line.trim()).where((line) => line.isNotEmpty).toList();
  final objects = <Map<String, dynamic>>[];
  for (final line in lines) {
    if (!line.startsWith('{')) continue;
    try {
      if (jsonDecode(line) case final Map<String, dynamic> object) objects.add(object);
    } on FormatException {
      // Words that look like an object are not one.
    }
  }
  final last = lines.isEmpty ? null : lines.last;
  final Object? decoded;
  try {
    decoded = last == null || !last.startsWith('{') ? null : jsonDecode(last);
  } on FormatException {
    return const TrialFailed('The start did not end on one answer this window reads.');
  }
  if (objects.length != 1 || decoded is! Map<String, dynamic>) {
    return const TrialFailed('The start did not end on one answer this window reads.');
  }
  final read = decoded;
  final task = read['task'] is String && (read['task'] as String).isNotEmpty ? read['task'] as String : null;
  if (task == null) return const TrialFailed('The start did not name the task it made.');
  final commit = read['commit'] is String && (read['commit'] as String).isNotEmpty ? read['commit'] as String : null;
  if (commit != reviewed) {
    return TrialRefused(
      'The trial container holds ${commit == null ? 'no commit it names' : _short(commit)}, not ${_short(reviewed)} '
      'you reviewed, so nothing is run in it.',
      task: task,
      commit: commit,
    );
  }
  if (read['noAgent'] != true || read['mode'] != 'SHELL') {
    return TrialRefused(
      'The machine did not say the trial runs a shell without an agent, so nothing is run in it.',
      task: task,
      commit: commit,
    );
  }
  return TrialStarted(task);
}

String _short(String commit) => commit.length > 7 ? commit.substring(0, 7) : commit;
