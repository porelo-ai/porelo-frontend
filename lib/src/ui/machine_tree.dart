import 'package:porelo_frontend/client.dart';

import '../app/commands.dart';
import '../app/fleet_model.dart';
import '../app/host_progress.dart';
import '../app/machine_functions.dart';
import 'organization_token_words.dart';

export '../app/project_here.dart' show isAWorkRepository, workRepositoriesOf;

/// What a machine holds of one repository of a project: its row's words, whether it carries it (null where nobody
/// said), and why work cannot start in it there now, where it cannot.
typedef OnTheMachine = ({String words, bool? carried, String? startRefused, CentralStanding? central});

/// How a repository stands against central, for the chip at its row's end: the machine's word for it, and the words
/// that say it.
class CentralStanding {
  /// Constructor taking the machine's word ([state]) and the words said for it.
  const CentralStanding(this.state, this.words, {this.commits, this.why});

  /// The machine's word (`ahead`, `up-to-date`, `moved-on`, `cannot-say`, `no-central` or a later one), or
  /// `not-read` and `not-reported` where it gave none.
  final String state;

  /// What the chip says.
  final String words;

  /// How many commits it is ahead, where that was said; null otherwise, never none.
  final int? commits;

  /// The machine's own word for why it cannot say, where it gave one.
  final String? why;

  /// Whether work on the machine waits to be brought to central.
  bool get ahead => state == 'ahead';

  /// The tone it is said in, by what it asks of the person: ahead and moved on ask a look, cannot say is an error,
  /// and at central or a word this build does not know is quiet.
  String get toneWords => switch (state) {
    'ahead' || 'moved-on' => 'needs you',
    'cannot-say' => 'failed',
    _ => 'quiet',
  };
}

/// How [repository] stands against central on the machine, for its row's chip, as [repositoryOnTheMachine] reads the
/// rest: the daemon's word where it says one, the host's where it took the repository, not read where the machine was
/// not asked; null where the machine does not carry it or nobody says anything of it.
CentralStanding? centralOnTheMachine({
  required String repository,
  required HostProjectProgress? progress,
  required bool progressRead,
  Repository? listed,
}) {
  final row = progress?.repositories.where((each) => each.repository == repository).firstOrNull;
  final host = progressRead && row?.state == 'taken' ? (row?.central ?? const HostRepositoryCentral()) : null;
  final daemon = listed?.central;
  // The two may disagree, one older than the other: up to date never hides what is not.
  if (daemon != null && (daemon != 'up-to-date' || host == null || host.state == 'up-to-date')) {
    return centralOf(listed!);
  }
  // One the machine does not carry has no copy of its own to stand against central, whatever the host said.
  if (listed?.carriedHere == false) return null;
  if (host != null) return CentralStanding(host.state, host.words, commits: host.commits, why: host.why);
  if (!progressRead) return const CentralStanding('not-read', 'central: not read');
  if (listed?.carriedHere == true) return const CentralStanding('not-reported', 'central: not reported');
  return null;
}

/// How [listed] stands against central, as the machine whose daemon listed it says, where no organization's card
/// names the machine; not reported where it carries it and says nothing of central.
CentralStanding? centralOnAMachine(Repository listed) =>
    centralOf(listed) ??
    (listed.carriedHere == true ? const CentralStanding('not-reported', 'central: not reported') : null);

/// How [repository] stands against central in [centralWords], with the daemon's word; null where it says nothing.
CentralStanding? centralOf(Repository repository) => switch ((repository.central, centralWords(repository))) {
  (final String state, final String words) => CentralStanding(
    state,
    words,
    commits: switch (repository.ahead) {
      // A count says something only with when it was taken, as in the words.
      final ahead? when ahead > 0 && DateTime.tryParse(repository.aheadMeasured ?? '') != null => ahead,
      _ => null,
    },
    why: repository.centralWhy,
  ),
  _ => null,
};

/// What a machine an organization's card names holds of [repository] of [project], for its row on the project's page
/// opened from that machine: carried, not carried or held; the work running in it. Its state at central stands in a
/// chip of its own ([centralOnTheMachine]). [progress] is
/// what the machine said of the project, null where it said nothing of it; [progressRead] is false where the machine
/// was not asked, and [tasks] null where its work was not read: each then says not read, never none. What the
/// machine's own daemon says of it in [listed] is taken before any of these, where it says it, except that a project
/// the machine waits for a token for is never called carried, and says it waits for the token of [forge].
String repositoryOnTheMachine({
  required String project,
  required String repository,
  required HostProjectProgress? progress,
  required bool progressRead,
  required List<Task>? tasks,
  List<String>? carriedAlone,
  Repository? listed,
  bool taking = false,
  String forge = 'central forge',
}) {
  final held = _standing(
    repository: repository,
    progress: progress,
    progressRead: progressRead,
    carriedAlone: carriedAlone,
    listed: listed,
    forge: forge,
    taking: taking,
  ).words;
  return [held, workIn(project: project, repository: repository, listed: listed, tasks: tasks)].join(' · ');
}

/// Whether the machine carries [repository], as [repositoryOnTheMachine] words it: true where it carries or holds it,
/// false where it does not, null where nobody said or it is on its way there.
bool? carriedOnTheMachine({
  required String repository,
  required HostProjectProgress? progress,
  required bool progressRead,
  List<String>? carriedAlone,
  Repository? listed,
  bool taking = false,
  String forge = 'central forge',
}) => _standing(
  repository: repository,
  progress: progress,
  progressRead: progressRead,
  carriedAlone: carriedAlone,
  listed: listed,
  forge: forge,
  taking: taking,
).carried;

/// Why work cannot start in [repository] on the machine, as [repositoryOnTheMachine] words it: one it does not carry,
/// has not taken yet, or one of a project it waits for a token for; null where nothing said here refuses it.
String? startRefusedOnTheMachine({
  required String repository,
  required HostProjectProgress? progress,
  required bool progressRead,
  List<String>? carriedAlone,
  Repository? listed,
  bool taking = false,
  String forge = 'central forge',
}) => _standing(
  repository: repository,
  progress: progress,
  progressRead: progressRead,
  carriedAlone: carriedAlone,
  listed: listed,
  forge: forge,
  taking: taking,
).startRefused;

/// The states of a repository on its host that a wait of its project for the token does not touch.
const _waitsNot = {'taken', 'no-central', 'not-carried'};

/// Carried, not carried, held or waiting, in words and as a fact, with why work cannot start there, for
/// [repositoryOnTheMachine], [carriedOnTheMachine] and [startRefusedOnTheMachine].
({String words, bool? carried, String? startRefused}) _standing({
  required String repository,
  required HostProjectProgress? progress,
  required bool progressRead,
  List<String>? carriedAlone,
  Repository? listed,
  bool taking = false,
  String forge = 'central forge',
}) {
  final row = progress?.repositories.where((each) => each.repository == repository).firstOrNull;
  final alone = carriedAlone != null && carriedAlone.contains(repository);
  final notHere = carriedAlone != null && !alone;
  final daemonCarried = listed == null ? null : carriedWords(listed);
  final notCarried = 'This machine does not carry $repository, so work cannot start in it here.';
  // A wait the token handed on answers is said as being taken, never as asking for the token.
  final waits = taking && (progress?.waitsForToken ?? false) ? tokenTakenWords : waitingWords(progress, forge);
  if (listed?.carriedHere == false) {
    // Not carried here, so nothing of it is held here, whatever the project is.
    return (words: daemonCarried!, carried: false, startRefused: notCarried);
  }
  // Waiting for a token, the machine takes nothing more of the project, whatever its daemon lists: never called
  // carried. One it has taken already stays carried while it waits for another (seen live); one with no central
  // address, one the host does not carry, and one the organization puts on another machine do not wait here.
  if (progressRead && waits != null && !_waitsNot.contains(row?.state)) {
    if (notHere) return (words: 'not carried here', carried: false, startRefused: notCarried);
    return (
      words: waits,
      carried: null,
      startRefused: waits == tokenTakenWords
          ? 'The machine $waits, so work cannot start in $repository before it has taken it.'
          : 'The machine $waits, and takes no repository before then, so work cannot start in $repository.',
    );
  }
  // Held is the project's state: it holds only what the machine carries of it, never one the host left out or that is
  // still on its way. A host that lists no repositories says nothing of which, so only the left-out ones are excluded.
  final heldHere =
      listed?.carriedHere == true || (progress?.repositories.isEmpty ?? true ? !notHere : row?.state == 'taken');
  if (progressRead && progress?.state == 'held' && heldHere) {
    return (words: 'held: ${progress?.why ?? 'it has unpushed work'}', carried: true, startRefused: null);
  }
  if (daemonCarried != null) {
    return (
      words: alone ? 'carried here alone' : daemonCarried,
      carried: listed?.carriedHere,
      startRefused: listed?.carriedHere == false ? notCarried : null,
    );
  }
  if (!progressRead) {
    // What the organization planned for the machine is no word that it carries it.
    return notHere
        ? (words: 'not carried here', carried: false, startRefused: notCarried)
        : (words: 'carried: not read', carried: null, startRefused: null);
  }
  final notYet = 'The machine has not taken $repository yet, so work cannot start in it here.';
  return switch (row?.state) {
    'taken' => (words: alone ? 'carried here alone' : 'carried', carried: true, startRefused: null),
    'waiting' => (words: 'not carried yet', carried: null, startRefused: notYet),
    'no-central' => (words: 'not carried: it names no central address', carried: false, startRefused: notCarried),
    'not-carried' => (words: 'not carried here', carried: false, startRefused: notCarried),
    null => (words: notHere ? 'not carried here' : 'not carried', carried: false, startRefused: notCarried),
    // A word of a later host, shown as it comes.
    final state => (words: 'not carried: $state', carried: false, startRefused: notCarried),
  };
}

/// The work of [repository] of [project] for its row: as the machine whose daemon listed it as [listed] counts it,
/// else from the machine's list of work, [tasks], where that daemon lists it with no count at all and does not say it
/// does not carry it, as an older Porelo does; otherwise not reported, never none.
String workIn({
  required String project,
  required String repository,
  required Repository? listed,
  required List<Task>? tasks,
}) {
  if (listed == null) return 'tasks: not reported';
  if (countedIn(project: project, repository: listed, tasks: tasks) case final counted?) return counted;
  final uncounted = listed.tasks == null && listed.running == null;
  return uncounted && listed.carriedHere != false
      ? runningIn(project: project, repository: repository, tasks: tasks)
      : 'tasks: not reported';
}

/// What the machine whose daemon listed [listed] of [project] holds of it, for its row on the project's page opened
/// from that machine, where no organization's card names the machine: carried or not, and its work; its state at
/// central stands in a chip of its own ([centralOnAMachine]).
/// What that daemon does not say is said as before: [carried] is whether the machine carries the project for this
/// person, who has not taken it yet.
String repositoryOnAMachine({
  required String project,
  required Repository listed,
  required bool carried,
  required List<Task>? tasks,
}) => [
  switch (listed.carriedHere) {
    true when carried => 'carried, not taken yet',
    null => carried ? 'carried, not taken yet' : 'on the machine',
    _ => carriedWords(listed)!,
  },
  workIn(project: project, repository: listed.name, listed: listed, tasks: tasks),
].join(' · ');

/// Whether [repository] is carried on the machine whose daemon listed it, as that daemon says; null where it says
/// nothing of it, as on a machine that is no host of the project, which leaves the window's earlier way.
String? carriedWords(Repository repository) => switch (repository.carriedHere) {
  true => 'carried',
  false => 'not carried here',
  null => null,
};

/// How [repository] stands against central, as the machine whose daemon listed it says; null where it says nothing,
/// which is never up to date. A word of a later Porelo is shown as it comes, and a count ahead only with when it was
/// answered.
String? centralWords(Repository repository) {
  final ahead = repository.ahead;
  final when = DateTime.tryParse(repository.aheadMeasured ?? '');
  String commits(int n) => n == 1 ? '1 commit' : '$n commits';
  return switch (repository.central) {
    null => null,
    // Ahead by none says nothing of how far, as the host's own answer does not.
    'ahead' when ahead != null && ahead > 0 && when != null => '${commits(ahead)} ahead of central${_asOf(when)}',
    'ahead' => 'ahead of central, by how much not reported',
    'up-to-date' => 'at central',
    'moved-on' => 'central moved on',
    'cannot-say' => 'cannot say: ${centralWhyWords(repository.centralWhy) ?? 'no reason reported'}',
    'no-central' => 'no central forge',
    final state => 'central: $state',
  };
}

String _asOf(DateTime when) {
  final ago = DateTime.now().difference(when);
  if (ago.isNegative || ago.inMinutes < 1) return ', answered just now';
  if (ago.inMinutes < 60) return ', as of ${ago.inMinutes} minutes ago';
  if (ago.inHours < 48) return ', as of ${ago.inHours} hours ago';
  return ', as of ${ago.inDays} days ago';
}

/// The work of [repository] of [project], as the machine whose daemon listed it counts it, with the names of the
/// running work from [tasks] where they agree; null where the daemon does not count, which leaves [runningIn]. Not
/// read where [tasks] is null, as the machine does not answer now and its count is its last.
String? countedIn({required String project, required Repository repository, required List<Task>? tasks}) {
  final (counted, listedUp) = (repository.tasks, repository.running);
  if (counted == null || listedUp == null) return null;
  if (tasks == null) return 'tasks: not read';
  bool here(Task task) => task.project == project && task.repository == repository.name;
  // A task whose agent said its work is done is up, and counted so by the machine, but runs no work.
  final done = tasks.where((task) => here(task) && task.running && !task.runningWork).length;
  final up = listedUp - done < 0 ? 0 : listedUp - done;
  final names = [
    for (final task in tasks)
      if (task.runningWork && here(task)) task.shown == task.name ? task.task : task.shown,
  ];
  final of = '$up of ${counted == 1 ? '1 task' : '$counted tasks'} running';
  return names.isNotEmpty && names.length == up ? '$of: ${names.join(', ')}' : of;
}

/// The work running in [repository] of [project], by the names given at its start; not read where [tasks] is null.
String runningIn({required String project, required String repository, required List<Task>? tasks}) {
  if (tasks == null) return 'tasks: not read';
  final running = [
    for (final task in tasks)
      // From a machine that names no short one, its name within the project, as before.
      if (task.runningWork && task.project == project && task.repository == repository)
        task.shown == task.name ? task.task : task.shown,
  ];
  return switch (running.length) {
    0 => 'no task running',
    1 => '1 task running: ${running.single}',
    final count => '$count tasks running: ${running.join(', ')}',
  };
}

/// What can be done with one [repository] of a project on a machine, for its row's menu: [start] first, then what the
/// machine [fleet] watches serves of the rest. [notHere] is why what reads the project's file cannot run there.
List<Command> repositoryCommands({
  required Repository repository,
  required Command start,
  required FleetModel? fleet,
  Command? bringToCentral,
  Command? giveToken,
  String? notHere,
  void Function(String repository)? onSync,
  void Function(String repository)? onBackups,
  void Function(String repository)? onOpens,
  void Function(String repository)? onReach,
  void Function(String repository)? onTakeOut,
  String? takeOutUnavailable,
}) {
  final name = repository.name;
  Command repositoryCommand({
    required String id,
    required String label,
    required void Function(String repository)? run,
  }) => Command(
    id: id,
    label: label,
    group: 'Repositories',
    home: Home.repositoryRow,
    run: () => run?.call(name),
    unavailable: run == null ? notHere ?? 'This repository is not on this machine.' : null,
  );
  return [
    start,
    if (bringToCentral case final bring? when bring.visible) bring,
    ?giveToken,
    repositoryCommand(id: 'sync $name', label: "Ask $name's upstream how far behind it is, now", run: onSync),
    repositoryCommand(id: 'backups $name', label: 'Backups of $name', run: onBackups),
    repositoryCommand(id: 'opens $name', label: 'Show what work in $name would open, creating nothing', run: onOpens),
    repositoryCommand(
      id: 'reach $name',
      label: 'What $name may reach, on top of what the project grants',
      run: onReach,
    ),
    if (onTakeOut case final takeOut?)
      Command(
        id: 'take-out $name',
        label: 'Take it out of default',
        group: 'Repositories',
        home: Home.repositoryRow,
        run: () => takeOut(name),
        unavailable: takeOutUnavailable,
      ),
    if (repository.limits case final limits?)
      Command(
        id: 'limits $name',
        label: 'Its limits: ${limits.words}',
        group: 'Repositories',
        home: Home.repositoryRow,
        run: () {},
        unavailable: 'Limits are set in the project repository.',
      ),
  ].servedBy(fleet);
}
