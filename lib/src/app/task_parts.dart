import 'package:porelo_block/porelo_block.dart' show taskProtectionSentences;
import 'package:porelo_frontend/client.dart';

import 'shown_text.dart' show lineShownWithin;
import 'start_refusals.dart' show rightLabel, shownName;

/// What stands where the machine did not say a part of a task's start: never *none*, the default set or own work.
const notSaid = 'not said';

/// The longest pull request address a machine takes, so one it lists is shown whole.
const _longestAddress = 2048;

/// The workspace [task] was started with, for a person: the kind the machine recorded, the place of another task's
/// work, and the tasks whose landed work it reads beside it, called as [called] says. A kind this build does not know is
/// said by its name.
String workspaceWords(Task task, {String Function(String task)? called}) {
  final kind = switch (task.workspace) {
    null => notSaid,
    'own' => 'its own work',
    'foreign' => switch (_placeWords(task.place, called)) {
      '' => "another task's work, frozen and read only",
      final place => "another task's work, frozen and read only: $place",
    },
    'readOnly' => 'one repository, read only, with no gate',
    'allRepositories' => 'every repository, read only, with no gate',
    'none' => 'none: an empty directory, with no gate',
    final other => switch (shownName(other)) {
      '' => notSaid,
      final name => name,
    },
  };
  return switch (task.readLanded) {
    null => '$kind\nlanded work it reads: $notSaid',
    [] => kind,
    final tasks => '$kind\nreads the landed work of ${tasks.map((each) => _task(each, called)).join(', ')}',
  };
}

/// The equipment [task] was started with, for a person: whether it holds the project's services. At a pull request
/// it writes as the forge instance's account, the person's credential, which is no choice and not said.
String equipmentWords(Task task) => switch (task.projectServices) {
  null => "the project's services: $notSaid",
  true => "the project's services",
  false => "none of the project's services",
};

/// The rights [task] holds, one line each in plain words, a right this build does not know by its name: `none` for a
/// task holding no right, which is not one whose machine did not say. A name with nothing to show is said as that,
/// never left out and never read as a right the task holds.
String rightsWords(Task task) => switch (task.rights) {
  null => notSaid,
  [] => 'none',
  final rights => rights.map((right) => shownName(right).isEmpty ? _unnamedRight : rightLabel(right)).join('\n'),
};

/// The runtime [task]'s container runs under and, one line each, the protections it is without; *not known* where
/// none was recorded, and null for the standard runtime. A word this build does not know stands there as the machine gave it.
String? runtimeWords(Task task) => switch (task.runtime) {
  null => 'not known',
  'standard' => null,
  final runtime => [
    runtime == 'gvisor' ? 'gVisor' : machineWord(runtime, 'a runtime the machine did not name'),
    if (task.lacks case final lacks?)
      for (final word in lacks)
        taskProtectionSentences[word] ?? machineWord(word, 'a protection the machine did not name')
    else
      'protections it lacks: $notSaid',
  ].join('\n'),
};

/// [word] as the machine gave it, on one line, or [unnamed] where it holds nothing.
String machineWord(String word, String unnamed) => word.trim().isEmpty ? unnamed : lineShownWithin(word, 64);

const _unnamedRight = 'a right the machine did not name';

/// Where a run works, for a person; empty where [place] names nothing. Every part is the machine's text, shown
/// without controls so none adds a line of its own.
String _placeWords(RunPlace? place, String Function(String task)? called) => switch (place) {
  RunPlace(gatePush: (repository: final repository?, :final name)) =>
    'the push ${_task(name, called)} in ${_named(repository)} at the gate',
  RunPlace(gatePush: (repository: null, :final name)) => 'the push ${_task(name, called)} at the gate',
  RunPlace(pullRequest: final address?) => 'the pull request ${shownName(address, most: _longestAddress)}',
  RunPlace(ownPullRequest: true) => 'its own pull request',
  _ => '',
};

/// What a person calls the task the machine names [task].
String _task(String task, String Function(String task)? called) => switch (shownName(task)) {
  '' => _named(task),
  final shown => called?.call(shown) ?? taskNameShown([shown]),
};

/// A name the machine sent, or that it sent none that can be shown.
String _named(String name) => switch (shownName(name)) {
  '' => 'one the machine did not name',
  final shown => shown,
};
