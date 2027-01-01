import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/ui/operations.dart';
import 'package:xterm/xterm.dart';

import 'e2e.dart';
import 'rehearsal.dart';

/// A real idea's walk, as `tool/walk_idea.sh` names it: the project, the planner it started, the planner's
/// probe and the forge the project's repositories are on.
abstract final class Walk {
  /// The project the window and the probe name.
  static String get project => _required('PORELO_WALK_PROJECT');

  /// The project porelo runs the walk's tasks under, which knows the issue repository.
  static String get poreloProject => _required('PORELO_WALK_PORELO_PROJECT');

  /// The agent every task of the walk runs.
  static String get agent => _required('PORELO_WALK_AGENT');

  /// That agent's model.
  static String get model => _required('PORELO_WALK_MODEL');

  /// The planner's read-only probe.
  static String get probe => _required('PORELO_WALK_PROBE');

  /// The planner the driver started for the run.
  static String get planner => _required('PORELO_WALK_PLANNER');

  /// The project repository's clone URL.
  static String get ownUrl => _required('PORELO_WALK_OWN_URL');

  /// The clone URL of the forge's repository [name], beside the project's own and spelled as it is.
  static String urlOf(String name) =>
      '${ownUrl.substring(0, ownUrl.lastIndexOf('/') + 1)}$name${ownUrl.endsWith('.git') ? '.git' : ''}';

  /// The repositories the issues are worked in, one issue, one builder and one reader each.
  static List<String> get issueRepositories => _required('PORELO_WALK_ISSUE_REPOS').split(' ');

  /// The tip of the issue repository [repository] when the run started.
  static String issueHeadOf(String repository) {
    for (final each in _required('PORELO_WALK_ISSUE_HEADS').split(' ')) {
      if (each.startsWith('$repository=')) return each.substring(repository.length + 1);
    }
    throw StateError('PORELO_WALK_ISSUE_HEADS names no tip of $repository');
  }

  /// When the run started, UTC, as the probe's `records` takes it.
  static String get since => _required('PORELO_WALK_SINCE');

  /// How long a task's agent may work.
  static Duration get taskDeadline =>
      Duration(minutes: int.tryParse(Platform.environment['PORELO_WALK_TASK_MINUTES'] ?? '') ?? 30);

  /// How long a started task may take to be bound to the planner's offer it answers, which the window reports some
  /// time after porelo lists the task.
  static Duration get bindDeadline =>
      Duration(minutes: int.tryParse(Platform.environment['PORELO_WALK_TASK_MINUTES'] ?? '') ?? 10);

  /// What the agent the person talks with is told to end its session.
  static String get quit {
    final said = Platform.environment['PORELO_WALK_AGENT_QUIT'] ?? '';
    return said.isEmpty ? '/quit' : said;
  }

  /// The story's title, told the discussion so the probe can find the story by it.
  static String get title => 'A hello file for $project';

  /// The idea in the person's first words: everything the discussion's brief asks, so its agent need not ask.
  static String get idea => switch (issueRepositories) {
    [final one] =>
      'Title: $title. A user gains a file hello.txt at the top of the repository $one that says hello. The test '
          'that shows it works: hello.txt is in $one and says hello. Priority: Low. It concerns the repository $one '
          'alone, with one issue of size S that an Agent works. I agree with this as written: write it down without '
          'asking further.',
    final several =>
      'Title: $title. A user gains a file hello.txt at the top of each of the repositories ${_named(several)} that '
          'says hello. The test that shows it works: hello.txt is in each of them and says hello. Priority: Low. It '
          'concerns the repositories ${_named(several)}, with one issue of size S in each that an Agent works, each '
          'issue changing only its own repository and waiting on no other. I agree with this as written: write it '
          'down without asking further.',
  };

  /// The state a new story stands in, the one it is pre-analyzed in and the one its first issues are made in, as the
  /// walk's own workflow names them.
  static const newState = 'Idea', preAnalysis = 'In Pre-Analysis', accepted = 'Accepted';

  /// The person's first words to the board's assistant: the story alone, as its issues are found in its pre-analysis.
  static String get storyWords =>
      'Make one new story, without any issue. Title: $title. Gain: a user gains a file hello.txt at the top of '
      '${_placed(issueRepositories)} that says hello. Test: hello.txt is there and says hello. Priority: Low. '
      'Its issues are found later, so make none. I agree with this as written: make the story without asking further.';

  /// The person's yes to the first issues, which names them whole, so that it holds whatever the assistant proposed.
  static String get issueWords =>
      'Yes. Make exactly these issues under the story, whatever you proposed, and no other: '
      '${issueRepositories.map(_issueIn).join('; ')}. '
      'Each changes only its own repository and waits on no other. Make them in $accepted now, without asking further.';

  static String _issueIn(String repository) =>
      'one in the repository $repository, titled "Add hello.txt to $repository", size S, worked by an Agent; what must '
      'be true: hello.txt at the top of $repository says hello';

  static String _placed(List<String> names) =>
      names.length == 1 ? 'the repository ${names.single}' : 'each of the repositories ${_named(names)}';

  static String _named(List<String> names) => '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';

  static String _required(String variable) {
    final value = Platform.environment[variable] ?? '';
    if (value.isEmpty) throw StateError('$variable is not set: run this through tool/walk_idea.sh');
    return value;
  }

  /// The story the idea was saved as, once the probe named it.
  static String? story;

  /// The story's issues as the probe listed them last.
  static List<({String id, String repository, String state})> issues = [];

  /// The containers of the project's tasks before the step that starts one.
  static Set<String> tasksBefore = {};

  /// The container of the discussion, or of the assistant the person talked with last, once it was seen.
  static String? discussion;

  /// The builders' and the readers' containers, one per issue, once each was seen.
  static List<String> builders = [], readers = [];

  /// The issues whose reading stopped on the reader's blocking findings, with their repositories, once they were read:
  /// kept for a resume, since the planner names them no more once the person chose.
  static List<({String id, String repository})> stopped = [];
}

/// Runs one step of the walk: a picture of the window where it fails, and one line `OK` or `FAIL` in the steps file
/// the driver reads, the failure's words with it.
///
/// A run taken up again from step `PORELO_WALK_FROM` skips the steps before it, step 1 excepted, which opens the
/// planning; what they found is read back from the state file `PORELO_WALK_STATE`, which every step that held writes.
Future<void> walked(WidgetTester tester, String step, Future<void> Function() body) async {
  final number = int.tryParse(step.split(' ').first) ?? 0;
  final from = int.tryParse(Platform.environment['PORELO_WALK_FROM'] ?? '') ?? 1;
  if (!_stateRead) {
    _stateRead = true;
    if (from > 1) _readState();
  }
  if (number > 1 && number < from) {
    noteStep('SKIPPED $step: taken up again from step $from');
    return;
  }
  try {
    await pictured(tester, body);
  } catch (failure) {
    noteStep('FAIL $step: ${'$failure'.replaceAll('\n', ' | ')}');
    rethrow;
  }
  noteStep('OK $step');
  _writeState();
}

bool _stateRead = false;

File? get _stateFile => switch (Platform.environment['PORELO_WALK_STATE'] ?? '') {
  '' => null,
  final path => File(path),
};

void _writeState() => _stateFile?.writeAsStringSync(
  jsonEncode({
    'story': Walk.story,
    'issues': [
      for (final each in Walk.issues) [each.id, each.repository, each.state],
    ],
    'tasksBefore': Walk.tasksBefore.toList(),
    'discussion': Walk.discussion,
    'builders': Walk.builders,
    'readers': Walk.readers,
    'stopped': [
      for (final each in Walk.stopped) [each.id, each.repository],
    ],
  }),
  flush: true,
);

void _readState() {
  final file = _stateFile;
  if (file == null || !file.existsSync()) return;
  final state = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  Walk.story = state['story'] as String?;
  Walk.issues = [
    for (final each in (state['issues'] as List? ?? const []).cast<List<dynamic>>())
      (id: each[0] as String, repository: each[1] as String, state: each[2] as String),
  ];
  Walk.tasksBefore = {...(state['tasksBefore'] as List? ?? const []).cast<String>()};
  Walk.discussion = state['discussion'] as String?;
  Walk.builders = [...(state['builders'] as List? ?? const []).cast<String>()];
  Walk.readers = [...(state['readers'] as List? ?? const []).cast<String>()];
  Walk.stopped = [
    for (final each in (state['stopped'] as List? ?? const []).cast<List<dynamic>>())
      (id: each[0] as String, repository: each[1] as String),
  ];
}

/// Adds [line] to the steps file the driver reads, where it names one.
void noteStep(String line) {
  final into = Platform.environment['PORELO_WALK_STEPS'] ?? '';
  if (into.isNotEmpty) File(into).writeAsStringSync('$line\n', mode: FileMode.append, flush: true);
}

/// The account's own runtime directory: the test's is one of `tool/e2e.sh`'s own, which porelo does not answer in.
Future<String> theAccountsRuntime() async =>
    _runtime ??= '/run/user/${((await Process.run('id', ['-u'])).stdout as String).trim()}';
String? _runtime;

/// Asks the planner's probe [check] and answers what it printed; a check that does not hold fails the step with what
/// the probe asked and got, and one that cannot run fails it saying so.
Future<String> probe(List<String> check) async {
  final ran = await _probe(check);
  return switch (ran.exitCode) {
    0 => ran.stdout as String,
    1 => fail('the probe did not find ${check.join(' ')}: ${ran.stderr}${ran.stdout}'),
    _ => fail('the probe could not run ${check.join(' ')} (exit ${ran.exitCode}): ${ran.stderr}${ran.stdout}'),
  };
}

/// The tasks the planner's run of [story] holds, each bound to the offer it answers: an offer the window has not
/// reported started yet has none, and is no task of the run here.
Future<Set<String>> theRunsTasks(String story) async {
  final ran = await _probe(['work', story, 'started']);
  return {
    for (final line in '${ran.stdout}'.split('\n'))
      if (RegExp(r'^\s*task (\S+) ').firstMatch(line) case final found?) found.group(1)!,
  };
}

/// Whether every issue of [story] stands in one of [states] on the board, whatever its attention.
Future<bool> everyIssueIn(String story, Set<String> states) async {
  final ran = await _probe(['issues', story]);
  if (ran.exitCode != 0) return false;
  final standing = {
    for (final line in '${ran.stdout}'.split('\n'))
      if (RegExp(r'^\s*(\S+) \S+ (.+?) worker=').firstMatch(line) case final found?) found.group(1)!: found.group(2)!,
  };
  return Walk.issues.every((issue) => states.contains(standing[issue.id]));
}

/// Whether every task in [containers] is one of the planner's run of [story]: its offer bound, so what the planner
/// says of the run and its issues already counts it.
Future<bool> everyTaskBound(String story, List<String> containers) async {
  final bound = await theRunsTasks(story);
  for (final container in containers) {
    if (!bound.contains('${(await theTask(container))['task'] ?? ''}')) return false;
  }
  return true;
}

/// Waits until every task in [containers] is bound to its offer in the planner's run, at most [Walk.bindDeadline].
Future<void> untilEveryTaskBound(WidgetTester tester, List<String> containers, String what) => pumpUntil(
  tester,
  () => everyTaskBound(Walk.story!, containers),
  timeout: Walk.bindDeadline,
  what: 'the planner to hold $what as tasks of its run',
);

/// Whether the probe's [check] holds now: for a wait, which asks again rather than failing.
Future<bool> probeHolds(List<String> check) async => (await _probe(check)).exitCode == 0;

Future<ProcessResult> _probe(List<String> check) async {
  // The run's planner and porelo both answer under the account's runtime directory.
  final ran = await Process.run(
    Walk.probe,
    check,
    environment: {
      'PLANNER_PROJECT': Walk.project,
      'PORELO_PROJECT': Walk.poreloProject,
      'XDG_RUNTIME_DIR': await theAccountsRuntime(),
    },
  );
  // Blanked before anything reads it: what the probe printed reaches the probe log, the steps, a failure's words and
  // the test's output.
  final blanked = ProcessResult(
    ran.pid,
    ran.exitCode,
    withoutSecrets('${ran.stdout}'),
    withoutSecrets('${ran.stderr}'),
  );
  _logProbe(check, blanked);
  return blanked;
}

/// [text] with every secret the walk may come by blanked to `<token>`: a forge token of the window's environment and the provider's key where its file can be read here. The driver blanks its own forge token
/// and the provider key once more in every file it brings back.
String withoutSecrets(String text) {
  for (final secret in _secrets()) {
    text = text.replaceAll(secret, '<token>');
  }
  return text;
}

/// Writes one call of the probe into the run's probe log, `PORELO_WALK_PROBE_LOG`: when, what was asked, its exit code
/// and all it printed, held or not; its caller has blanked the secrets in it.
void _logProbe(List<String> check, ProcessResult ran) {
  final into = Platform.environment['PORELO_WALK_PROBE_LOG'] ?? '';
  if (into.isEmpty) return;
  String said(Object? output) {
    final text = '$output'.trimRight();
    return text.isEmpty ? '' : text.replaceAll(RegExp('^', multiLine: true), '    ');
  }

  final stdout = said(ran.stdout);
  final stderr = said(ran.stderr);
  File(into).writeAsStringSync(
    '${DateTime.now().toUtc().toIso8601String()} planner-probe.sh ${check.join(' ')}: exit ${ran.exitCode}\n'
    '${stdout.isEmpty ? '' : '  stdout:\n$stdout\n'}'
    '${stderr.isEmpty ? '' : '  stderr:\n$stderr\n'}',
    mode: FileMode.append,
    flush: true,
  );
}

/// The secrets a probe's output could carry: a forge token of the environment, and the provider's key, read from its
/// file where the walk names one this window can read.
List<String> _secrets() {
  final tokens = <String>[
    for (final name in ['PORELO_FORGE_TOKEN', 'GH_TOKEN', 'GITHUB_TOKEN'])
      if ((Platform.environment[name] ?? '').length >= 8) Platform.environment[name]!,
  ];
  for (final name in ['WALK_PROVIDER_KEY_FILE', 'PORELO_WALK_PROVIDER_KEY_FILE']) {
    final file = Platform.environment[name] ?? '';
    if (file.isEmpty) continue;
    try {
      final key = File(file).readAsStringSync().trim();
      if (key.length >= 8) tokens.add(key);
    } on FileSystemException {
      // Not readable here: the driver blanks it in what it brings back.
    }
  }
  return tokens;
}

/// The issue of the second issue repository, which the moving-on story's seed gives a fault its reader blocks on; fails
/// where the walk was given fewer than two issue repositories.
({String id, String repository, String state}) theSecondIssue() {
  final repositories = Walk.issueRepositories;
  if (repositories.length < 2) {
    fail(
      'this story needs two issue repositories, the second seeded with a fault; the walk names ${repositories.join(', ')}',
    );
  }
  return Walk.issues.firstWhere(
    (each) => each.repository == repositories[1],
    orElse: () => fail('asked the story for the issue of ${repositories[1]}; it holds none'),
  );
}

/// The commit the builder in [container] landed its work in [repository] as: from porelo's row of the task, where it
/// names one, else from porelo's event log on this machine, the last accepted push of this run's project that arrived
/// at that task's gate since the run began; the log names the task by its name or its container. Never the repository's tip at the run's start, the seed's: null where
/// neither names another.
Future<String?> theLandedCommitOf(String container, String repository) async {
  final seeded = Walk.issueHeadOf(repository);
  bool builders(String commit) => _fullCommit.hasMatch(commit) && commit != seeded;
  final row = (await theProjectsTasks()).where((each) => theContainerOf(each) == container).firstOrNull;
  final landed = row?['landed'];
  if (landed is List) {
    for (final entry in landed.reversed) {
      if (entry case {'commit': final String commit} when builders(commit)) return commit;
    }
  }
  final began = DateTime.parse(Walk.since);
  final state = Platform.environment['XDG_STATE_HOME'] ?? '${Platform.environment['HOME']}/.local/state';
  final events = File('$state/porelo/events.jsonl');
  if (!events.existsSync()) return null;
  String? commit;
  for (final line in events.readAsLinesSync()) {
    final Object? event;
    try {
      event = jsonDecode(line);
    } on FormatException {
      continue;
    }
    if (event
        case {
          'kind': 'arrived',
          'at': final String at,
          'project': final String project,
          'task': final String task,
          'detail': final String detail,
        }
        when (task == container || 'porelo-${project}_$task' == container) &&
            project == Walk.poreloProject &&
            !(DateTime.tryParse(at)?.isBefore(began) ?? true)) {
      final arrived = RegExp(r'^[0-9a-f]+\.\.([0-9a-f]{40,64}) arrived .*: accepted$').firstMatch(detail);
      if (arrived != null && builders(arrived.group(1)!)) commit = arrived.group(1);
    }
  }
  return commit;
}

final _fullCommit = RegExp(r'^[0-9a-f]{40,64}$');

/// Asks the probe whether the forge holds the commit each builder landed, in the builder's repository, and notes what
/// it printed; fails where no landed commit is named or the forge lacks it. A probe without that check is noted, not
/// failed.
Future<void> theForgeHoldsTheLandedCommits() async {
  for (final builder in Walk.builders) {
    final repository = '${(await theTask(builder))['repository'] ?? ''}';
    if (repository.isEmpty) fail('asked porelo for the repository $builder works in; it names none');
    final commit = await theLandedCommitOf(builder, repository);
    if (commit == null) {
      fail(
        "asked porelo's row and this run's event log for the commit $builder landed in $repository, other than its "
        'tip at the start; neither names one',
      );
    }
    final check = ['forge-commit', Walk.urlOf(repository), commit];
    final ran = await _probe(check);
    final said = '${ran.stderr}${ran.stdout}';
    switch (ran.exitCode) {
      case 0:
        noteStep('   $repository holds $commit:');
        noteStep(said.trimRight().replaceAll(RegExp('^', multiLine: true), '   '));
      case 2 when said.contains('unknown check') || said.contains('unknown command'):
        noteStep('   $repository: forge-commit is not in this probe; $commit not asked of the forge');
      case 1:
        fail('the forge of $repository does not hold the landed commit $commit: $said');
      default:
        fail('the probe could not run ${check.join(' ')} (exit ${ran.exitCode}): $said');
    }
  }
}

/// Runs [script] in the account's login shell, as porelo is reached from a terminal on the machine.
Future<String> inTheAccount(String script) async {
  final ran = await Process.run('bash', ['-lc', script], environment: {'XDG_RUNTIME_DIR': await theAccountsRuntime()});
  if (ran.exitCode != 0) throw StateError('`$script` failed with exit ${ran.exitCode}: ${ran.stderr}');
  return ran.stdout as String;
}

/// The project's tasks as porelo on the machine lists them, never as the window shows them.
Future<List<Map<String, dynamic>>> theProjectsTasks() => tasksOf(Walk.poreloProject);

/// The tasks of [project] as porelo on the machine lists them, never as the window shows them; [run] runs a script in
/// the account that is asked.
Future<List<Map<String, dynamic>>> tasksOf(
  String project, {
  Future<String> Function(String script) run = inTheAccount,
}) async {
  final said = await run('porelo task list --json');
  final Object? listed;
  try {
    listed = jsonDecode(said);
  } on FormatException {
    fail('porelo task list --json printed no JSON: $said');
  }
  final tasks = switch (listed) {
    {'tasks': final List<dynamic> all} => all,
    _ => fail('porelo task list --json printed no list of tasks: $said'),
  };
  return [
    for (final each in tasks.whereType<Map<String, dynamic>>())
      if (each['project'] == project) each,
  ];
}

/// A task's container, as porelo names it.
String theContainerOf(Map<String, dynamic> task) => '${task['container'] ?? task['name'] ?? ''}';

/// Whether porelo says the task's agent ended: its end recorded, or the task no longer running.
bool hasEnded(Map<String, dynamic> task) =>
    task['agentEnded'] != null || task['agent_ended'] != null || task['ended'] != null || task['running'] == false;

/// Notes the project's tasks, so [theNewTask] finds only one started after.
Future<void> noteTheTasks() async =>
    Walk.tasksBefore = {for (final each in await theProjectsTasks()) theContainerOf(each)};

/// The task porelo lists that was not there when [noteTheTasks] last noted, once it is: at most [within].
Future<Map<String, dynamic>> theNewTask(
  WidgetTester tester,
  String what, {
  Duration within = const Duration(minutes: 5),
}) async => (await theNewTasks(tester, what, 1, within: within)).single;

/// The [count] tasks porelo lists that were not there when [noteTheTasks] last noted, once there are: at most
/// [within].
Future<List<Map<String, dynamic>>> theNewTasks(
  WidgetTester tester,
  String what,
  int count, {
  Duration within = const Duration(minutes: 5),
}) async {
  var found = <Map<String, dynamic>>[];
  await pumpUntil(
    tester,
    () async {
      found = (await theProjectsTasks()).where((each) => !Walk.tasksBefore.contains(theContainerOf(each))).toList();
      return found.length >= count;
    },
    timeout: within,
    what: 'porelo to list $what of ${Walk.poreloProject}, $count of them',
  );
  found = found.sublist(0, count);
  // The driver's clean-up takes the forge's branches and pull requests of these tasks away.
  final into = Platform.environment['PORELO_WALK_TASKS'] ?? '';
  if (into.isNotEmpty) {
    for (final each in found) {
      File(into)
          .writeAsStringSync('${theContainerOf(each)} ${each['task'] ?? ''}\n', mode: FileMode.append, flush: true);
    }
  }
  return found;
}

/// The issue the task in [container] works, by the repository porelo lists it in; null where no issue is in it.
Future<String?> theIssueOf(String container) async {
  final repository = (await theTask(container))['repository'];
  return Walk.issues.where((issue) => issue.repository == repository).firstOrNull?.id;
}

/// Whether porelo lists [container] no longer.
Future<bool> isGone(String container) async =>
    (await theProjectsTasks()).every((each) => theContainerOf(each) != container);

/// The task in [container] as porelo lists it now; fails where porelo lists it no longer.
Future<Map<String, dynamic>> theTask(String container) async =>
    (await theProjectsTasks()).where((each) => theContainerOf(each) == container).firstOrNull ??
    fail('porelo no longer lists $container');

/// Waits until porelo says the agent in [container] ended, at most [within]; fails at once where the task is gone, and
/// fast where the same failure is read three times in a row (porelo not answering, or the planner raising [issue]).
///
/// With [goneIsEnded], porelo no longer listing it counts as its end: a task that read its whole project is removed
/// when its run ends, and is then answered as an empty record.
Future<Map<String, dynamic>> untilItEnds(
  WidgetTester tester,
  String container, {
  required Duration within,
  String? issue,
  bool goneIsEnded = false,
}) async {
  final by = DateTime.now().add(within);
  String? last;
  var again = 0;
  while (true) {
    String? failure;
    try {
      if (goneIsEnded && await isGone(container)) return const {};
      final task = await theTask(container);
      if (hasEnded(task)) return task;
      if (issue != null && !await probeHolds(['attention', issue, 'NONE'])) {
        failure = 'the planner raises attention on $issue';
      }
    } on StateError catch (error) {
      failure = '$error';
    }
    if (failure != null) {
      again = failure == last ? again + 1 : 1;
      last = failure;
      if (again >= 3) fail('$container did not end, and the same failure came three times: $failure');
    } else {
      again = 0;
      last = null;
    }
    if (DateTime.now().isAfter(by)) fail('$container did not end within ${within.inMinutes} minutes');
    await pumpFor(tester, const Duration(seconds: 20));
  }
}

/// Whether a process of this account runs the planner the driver started for the run.
bool theRunsPlannerRuns() => plannerRunsFrom(Walk.planner);

/// Where this computer's planner writes its address, as the window reads it: under `%LOCALAPPDATA%` on Windows, under
/// the window's runtime directory elsewhere.
String plannerAddressFile() => Platform.isWindows
    ? '${Platform.environment['LOCALAPPDATA'] ?? ''}\\porelo-planner\\planner.json'
    : '${Platform.environment['XDG_RUNTIME_DIR'] ?? ''}/porelo-planner/planner.json';

/// Whether a process of this account runs the planner at [path].
bool plannerRunsFrom(String path) {
  final wanted = File(path).resolveSymbolicLinksSync();
  if (Platform.isWindows) {
    final listed = Process.runSync('powershell', [
      '-NoProfile',
      '-Command',
      'Get-Process -ErrorAction SilentlyContinue | ForEach-Object { \$_.Path }',
    ]);
    return '${listed.stdout}'.split(RegExp(r'\r?\n')).any((each) => each.trim().toLowerCase() == wanted.toLowerCase());
  }
  for (final each in Directory('/proc').listSync().whereType<Directory>()) {
    try {
      if (Link('${each.path}/exe').resolveSymbolicLinksSync() == wanted) return true;
    } on FileSystemException {
      // A process gone meanwhile, or another account's.
    }
  }
  return false;
}

/// The terminal of the session the window shows, once it shows one.
Future<Terminal> theSessionsTerminal(WidgetTester tester) async {
  final view = find.byType(TerminalView);
  await pumpUntil(tester, () => view.evaluate().isNotEmpty, timeout: const Duration(minutes: 2), what: 'a session');
  return tester.widget<TerminalView>(view.last).terminal;
}

/// Fills the dialog of Start assistant as the walk orders it, with the walk's agent and model, and starts it; [words]
/// replace the first words, which stay as the dialog holds them without. Answers the words sent. The assistant's
/// container is [Walk.discussion] from then on.
Future<String> startTheAssistant(WidgetTester tester, {String? words}) async {
  await noteTheTasks();
  final field = find.byKey(const Key('assistant-words'));
  final next = find.byKey(const Key('wizard-next'));
  final start = find.byKey(const Key('wizard-start'));
  // Its first page where the project's file does not let an assistant write to the board.
  final lacking = find.byKey(const Key('assistant-copy-lines'));
  if (lacking.evaluate().isNotEmpty) fail("the project's file lacks the lines an assistant needs");
  if (words != null) {
    await tester.enterText(field, words);
    await pumpFor(tester);
  }
  final sent = tester
      .widget<EditableText>(find.descendant(of: field, matching: find.byType(EditableText)))
      .controller
      .text;
  await _pressOnceOffered(tester, next, 'the next page of Start assistant');
  final agent = find.byKey(const Key('assistant-agent'));
  final list = find.descendant(
    of: agent,
    matching: find.byWidgetPredicate((widget) => widget is DropdownButton<String>),
  );
  // The list takes no tap before the machine named its agents.
  await pumpUntil(
    tester,
    () => list.evaluate().isNotEmpty && (tester.widget<DropdownButton<String>>(list).items?.isNotEmpty ?? false),
    timeout: const Duration(minutes: 2),
    what: 'Start assistant to offer its agents',
  );
  await tester.tap(agent);
  await pumpFor(tester);
  final choice = find.byKey(ValueKey<String>('start-agent-choice ${Walk.agent}'));
  await pumpUntil(tester, () => choice.evaluate().isNotEmpty, what: 'the machine to offer ${Walk.agent}');
  await tester.tap(choice.last);
  await pumpFor(tester);
  await tester.enterText(find.byKey(const Key('assistant-model')), Walk.model);
  await pumpFor(tester);
  await _pressOnceOffered(tester, next, 'the last page of Start assistant');
  await _pressOnceOffered(tester, start, 'Start it in Start assistant');
  await pumpUntil(tester, () => start.evaluate().isEmpty, what: 'Start assistant to close');
  Walk.discussion = theContainerOf(await theNewTask(tester, 'the assistant', within: const Duration(minutes: 10)));
  return sent;
}

/// Presses [button] once it is there and takes a press; [what] in the words of a failure.
Future<void> _pressOnceOffered(WidgetTester tester, Finder button, String what) async {
  await pumpUntil(
    tester,
    () => button.evaluate().isNotEmpty && tester.widget<ButtonStyleButton>(button).onPressed != null,
    timeout: const Duration(minutes: 2),
    what: '$what to be offered',
  );
  await tester.ensureVisible(button);
  await tester.tap(button);
  await pumpFor(tester);
}

/// Opens the assistant's terminal by [opens], which the board shows once the assistant is ready.
Future<Terminal> openTheAssistantsTerminal(WidgetTester tester, Finder opens, String what) async {
  await pumpUntil(tester, () => opens.evaluate().isNotEmpty, timeout: const Duration(minutes: 10), what: what);
  await tester.ensureVisible(opens.first);
  await pumpFor(tester);
  await tester.tap(opens.first);
  await pumpFor(tester);
  // A window started again for a run taken up does not know that nobody opened this one yet, and asks the person. In a
  // run of one window that sentence is a fault, and the wait below fails on it.
  final anew = find.byKey(const Key('running-new-terminal'));
  if ((int.tryParse(Platform.environment['PORELO_WALK_FROM'] ?? '') ?? 1) > 1) {
    await pumpFor(tester, const Duration(seconds: 3));
    if (anew.evaluate().isNotEmpty) {
      noteStep('   the window, started again, asks for a new terminal, which is pressed');
      await tester.tap(anew);
      await pumpFor(tester);
    }
  }
  // The one shown may still be that of the assistant before, which ended.
  final view = find.byType(TerminalView);
  Terminal? shown() => view.evaluate().isEmpty ? null : tester.widget<TerminalView>(view.last).terminal;
  await pumpUntil(
    tester,
    () => shown() != null && !identical(shown(), _talkedIn),
    timeout: const Duration(minutes: 2),
    what: "the assistant's terminal",
  );
  _talkedIn = shown()!;
  return _talkedIn!;
}

Terminal? _talkedIn;

/// Talks in [terminal] until [done]: each time the agent waits for the person, the next of [answers] is said, the last
/// one again where the agent asks once more; fails naming [what] where none of them brought it.
Future<void> talkUntil(
  WidgetTester tester,
  Terminal terminal,
  Future<bool> Function() done, {
  required List<String> answers,
  required String what,
}) async {
  for (final answer in [...answers, answers.last]) {
    await untilQuiet(tester, terminal, quiet: const Duration(minutes: 1), within: Walk.taskDeadline);
    if (await done()) return;
    await say(tester, terminal, answer);
  }
  await untilQuiet(tester, terminal, quiet: const Duration(seconds: 90), within: Walk.taskDeadline);
  await pumpUntil(tester, done, timeout: const Duration(minutes: 1), what: what);
}

/// Ends the assistant the person talks with in [terminal], as the person leaves it: first its agent, then the shell it
/// ends into. Waits until porelo says so.
Future<void> endTheAssistant(WidgetTester tester, Terminal terminal) async {
  // Its last answer may still be written after the board changed.
  await untilQuiet(tester, terminal, quiet: const Duration(seconds: 30), within: Walk.taskDeadline);
  await say(tester, terminal, Walk.quit);
  await untilQuiet(tester, terminal, quiet: const Duration(seconds: 10), within: const Duration(minutes: 2));
  await say(tester, terminal, 'exit');
  await untilItEnds(tester, Walk.discussion!, within: const Duration(minutes: 5), goneIsEnded: true);
}

/// Takes the walk's story and its issues from the planner where no earlier step noted them, as in a run that begins
/// with a story accepted already.
Future<void> knowTheStory() async {
  final story = Walk.story ??= (await probe(['story-id', Walk.title])).trim();
  if (Walk.issues.isEmpty) Walk.issues = await theStorysIssues(story);
  if (Walk.issues.isEmpty) fail('$story has no issue');
}

/// Types [words] into [terminal] and presses Enter, as a person at the keyboard.
Future<void> say(WidgetTester tester, Terminal terminal, String words) async {
  terminal.textInput(words);
  await pumpFor(tester, const Duration(milliseconds: 500));
  terminal.keyInput(TerminalKey.enter);
  await pumpFor(tester);
}

/// Waits until what [terminal] shows has not changed for [quiet]: the agent waits for the person. At most [within].
Future<void> untilQuiet(
  WidgetTester tester,
  Terminal terminal, {
  required Duration quiet,
  required Duration within,
}) async {
  final by = DateTime.now().add(within);
  var shown = _withoutTheStatusLine(terminal);
  var since = DateTime.now();
  while (DateTime.now().difference(since) < quiet) {
    if (DateTime.now().isAfter(by)) fail('the session did not fall quiet within ${within.inMinutes} minutes');
    await pumpFor(tester, const Duration(seconds: 2));
    final now = _withoutTheStatusLine(terminal);
    if (now != shown) {
      shown = now;
      since = DateTime.now();
    }
  }
}

/// What [terminal] shows without its last line: the session's tmux status line, whose clock moves on its own.
String _withoutTheStatusLine(Terminal terminal) {
  final lines = terminal.buffer.getText().split('\n').map((each) => each.trimRight()).toList();
  while (lines.isNotEmpty && lines.last.isEmpty) {
    lines.removeLast();
  }
  if (lines.isNotEmpty) lines.removeLast();
  return lines.join('\n');
}

/// The story's issues as the probe lists them, each `<id> <repository> <state> …`, with the state each is in.
Future<List<({String id, String repository, String state})>> theStorysIssues(String story) async => [
  for (final line in (await probe(['issues', story])).split('\n').where((each) => each.trim().isNotEmpty))
    switch (line.trim().split(RegExp(r'\s+'))) {
      [final id, final repository, final state, ...] => (id: id, repository: repository, state: state),
      _ => fail('the probe listed an issue of $story as "$line"'),
    },
];

/// Opens the story's page in the planning place, from its card on the board.
/// Scrolls each phase of the board down until [card] is built, as the person scrolls to a state below the phase's view:
/// a phase builds only the cards in its view. Answers whether it was found.
Future<bool> _scrolledToInAPhase(WidgetTester tester, Finder card) async {
  final phases = find.byWidgetPredicate(
    (widget) =>
        widget is CustomScrollView &&
        widget.key is ValueKey<String> &&
        (widget.key! as ValueKey<String>).value.startsWith('planning-phase-scroll '),
  );
  // Moved through the phase's scroll position, never by a drag, which would take a card along as a move.
  for (var at = 0; at < phases.evaluate().length; at++) {
    final position = tester
        .state<ScrollableState>(find.descendant(of: phases.at(at), matching: find.byType(Scrollable)).first)
        .position;
    while (card.evaluate().isEmpty && position.pixels < position.maxScrollExtent) {
      position.jumpTo(math.min(position.pixels + 200, position.maxScrollExtent));
      await tester.pump(const Duration(milliseconds: 100));
    }
    if (card.evaluate().isNotEmpty) return true;
  }
  return false;
}

/// The story's card on the board, shown and in view.
Future<Finder> theCardOnTheBoard(WidgetTester tester) async {
  await toThePlace(tester, 'planning');
  // A follow-up task the window started shows its start over the board; the person closes it to see the board again.
  final start = find.descendant(of: find.byType(OperationOutputView), matching: find.byTooltip('Close (Esc)'));
  if (start.evaluate().isNotEmpty) {
    await tester.tap(start.first);
    await pumpFor(tester);
  }
  final crumb = find.byKey(const Key('planning-crumb 0'));
  if (crumb.evaluate().isNotEmpty) {
    await tester.tap(crumb.first);
    await pumpFor(tester);
  }
  final card = find.byKey(Key('planning-story ${Walk.story}'));
  await pumpUntil(
    tester,
    () async => card.evaluate().isNotEmpty || await _scrolledToInAPhase(tester, card),
    timeout: const Duration(minutes: 2),
    what: 'the card of ${Walk.story}',
  );
  await tester.ensureVisible(card.first);
  await pumpFor(tester);
  return card;
}

/// Drags the story's card onto [state]'s box, as the person closes a story whose issues are all done: the planner
/// gives an open story no closed state of its own. Waits until the planner holds the story there.
Future<void> dropTheStoryOn(WidgetTester tester, String state) async {
  await dragTheStoryTo(tester, state);
  // A move that can do harm is warned of first, and the person goes on.
  final confirm = find.byKey(const Key('planning-move-confirm'));
  await pumpUntil(
    tester,
    () async {
      if (confirm.evaluate().isNotEmpty) {
        await tester.tap(confirm.first);
        await pumpFor(tester);
      }
      return probeHolds(['story-state', Walk.story!, state]);
    },
    timeout: const Duration(minutes: 2),
    what: 'the planner to hold ${Walk.story} in $state',
  );
}

/// Drags the story's card onto [state]'s box and lets it go there.
Future<void> dragTheStoryTo(WidgetTester tester, String state) async {
  final card = await theCardOnTheBoard(tester);
  final target = find.byKey(Key('planning-box $state'));
  await pumpUntil(tester, () => target.evaluate().isNotEmpty, what: 'the box of $state on the board');
  final gesture = await tester.startGesture(tester.getTopLeft(card.first) + const Offset(24, 16));
  await tester.pump(const Duration(milliseconds: 100));
  final to = tester.getCenter(target.first);
  final from = tester.getTopLeft(card.first) + const Offset(24, 16);
  for (var step = 1; step <= 10; step++) {
    await gesture.moveTo(Offset.lerp(from, to, step / 10)!);
    await tester.pump(const Duration(milliseconds: 50));
  }
  await gesture.up();
  await pumpFor(tester);
}

Future<void> toTheStory(WidgetTester tester) async {
  final card = await theCardOnTheBoard(tester);
  // On the card's id line: its middle may hold the fold of its issues, which unfolds them instead of opening the story.
  await tester.tapAt(tester.getTopLeft(card.first) + const Offset(24, 16));
  await pumpFor(tester);
  await pumpUntil(
    tester,
    () => find.byKey(Key('planning-move ${Walk.issues.first.id}')).evaluate().isNotEmpty,
    timeout: const Duration(minutes: 1),
    what: 'the issues of ${Walk.story}',
  );
}

/// The states a person may move [issue] to, in the board's order, as its menu offers them; the menu is closed again.
Future<List<String>> theMovesOffered(WidgetTester tester, String issue) async {
  // A menu that takes no moves yet opens empty; the reason it gives stands under it, on screen where this fails.
  await pumpUntil(
    tester,
    () {
      final button = find.byKey(Key('planning-move $issue'));
      return button.evaluate().isNotEmpty && tester.widget<InkWell>(button.first).onTap != null;
    },
    timeout: const Duration(minutes: 1),
    what: 'the state menu of $issue to take moves',
  );
  await tester.ensureVisible(find.byKey(Key('planning-move $issue')).first);
  await pumpFor(tester);
  await tester.tap(find.byKey(Key('planning-move $issue')).first);
  await pumpFor(tester);
  await _unfold(tester, 'Move to');
  final prefix = 'planning-move-to $issue ';
  final offered = [
    for (final each
        in find
            .byWidgetPredicate(
              (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith(prefix),
            )
            .evaluate())
      (each.widget.key! as ValueKey<String>).value.substring(prefix.length),
  ];
  await tester.tapAt(Offset.zero);
  await pumpFor(tester);
  // A closing menu still holds its picks for a while; the next move must not find them there.
  await pumpUntil(
    tester,
    () => find
        .byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith(prefix))
        .evaluate()
        .isEmpty,
    what: 'the menu of $issue to close',
  );
  return offered;
}

/// Scrolls each sideways list around [found] to its end, where a table wider than its pane keeps the issue's state;
/// through the scroll position, as no drag may take a card along.
Future<void> _sidewaysToTheEnd(WidgetTester tester, Finder found) async {
  final around = find.ancestor(of: found, matching: find.byType(Scrollable));
  for (final state in tester.stateList<ScrollableState>(around)) {
    if (axisDirectionToAxis(state.axisDirection) != Axis.horizontal) continue;
    state.position.jumpTo(state.position.maxScrollExtent);
  }
  await tester.pump(const Duration(milliseconds: 100));
}

/// Unfolds the [group] of an open state menu, which an issue with moves and starts both has.
Future<void> _unfold(WidgetTester tester, String group) async {
  final entry = find.widgetWithText(SubmenuButton, group);
  if (entry.evaluate().isEmpty) return;
  await tester.tap(entry.first);
  await pumpFor(tester);
}

/// Opens [issue]'s state menu on the story's page and picks the entry keyed [pick], [what] in the words of a failure.
Future<void> pickFromTheMoveMenu(WidgetTester tester, String issue, Key pick, String what) async {
  final move = find.byKey(Key('planning-move $issue'));
  final to = find.byKey(pick);
  // Right after a saved move the board is drawn again, and a tap on the next issue's menu may land on the old one:
  // the menu is opened again until it offers the move.
  final by = DateTime.now().add(const Duration(minutes: 1));
  // A tap that misses fails here rather than passing on with a warning: the page above the issues grows with a run's
  // sections, and a menu below the window took a pick that never reached it.
  final missedWarns = WidgetController.hitTestWarningShouldBeFatal;
  WidgetController.hitTestWarningShouldBeFatal = true;
  try {
    // A pick of a menu still closing is found but takes no tap: it is waited out, and the menu opened anew.
    while (to.hitTestable().evaluate().isEmpty && DateTime.now().isBefore(by)) {
      if (to.evaluate().isNotEmpty) {
        await pumpFor(tester);
        continue;
      }
      await pumpUntil(tester, () => move.evaluate().isNotEmpty, what: 'the move menu of $issue');
      await tester.ensureVisible(move.first);
      await _sidewaysToTheEnd(tester, move.first);
      await pumpFor(tester);
      // A page drawn again meanwhile stands at its top: it is scrolled to the menu anew.
      if (move.hitTestable().evaluate().isEmpty) continue;
      await tester.tap(move.hitTestable().first);
      await pumpFor(tester);
      await _unfold(tester, '$pick'.contains('planning-start-issue') ? 'Start' : 'Move to');
      if (to.evaluate().isEmpty) await pumpFor(tester, const Duration(seconds: 5));
      // A menu open without the pick is closed, or the next tap lands on it instead of the button.
      if (to.evaluate().isEmpty) {
        await tester.tapAt(Offset.zero);
        await pumpFor(tester);
      }
    }
    await pumpUntil(tester, () => to.evaluate().isNotEmpty, what: what);
    // A menu still scrolling to its item, or still fading in, takes no tap: the pick waits until it would land.
    await pumpUntil(tester, () => to.hitTestable().evaluate().isNotEmpty, what: '$what to take a tap');
    await tester.tap(to.hitTestable().last);
    await pumpFor(tester);
  } finally {
    WidgetController.hitTestWarningShouldBeFatal = missedWarns;
  }
}

/// Moves [issue] to [state] on the story's page and saves it, as a person does; fails with the board's words where the
/// planner refused it.
Future<void> moveAndSave(WidgetTester tester, String issue, String state) async {
  await pickFromTheMoveMenu(tester, issue, Key('planning-move-to $issue $state'), 'the move of $issue to $state');
  // A move is saved at once; one that can do harm is warned of first, and the person goes on.
  final confirm = find.byKey(const Key('planning-move-confirm'));
  final pending = find.byKey(Key('planning-move-pending $issue'));
  final error = find.byKey(const Key('planning-move-error'));
  await pumpUntil(
    tester,
    () => confirm.evaluate().isNotEmpty || pending.evaluate().isEmpty || error.evaluate().isNotEmpty,
    timeout: const Duration(minutes: 2),
    what: 'the planner to save the move of $issue to $state',
  );
  // Planning that changed since a confirm asks again (planning-move-warning-again): confirmed again, a few times at most.
  final again = find.byKey(const Key('planning-move-warning-again'));
  for (var asked = 0; confirm.evaluate().isNotEmpty; asked++) {
    if (asked == 3) fail('the move of $issue to $state was asked about again after three confirms');
    await tester.tap(confirm.first);
    await pumpFor(tester);
    // Taken: the question goes, or comes back marked as asked again.
    await pumpUntil(
      tester,
      () => confirm.evaluate().isEmpty || again.evaluate().isNotEmpty || error.evaluate().isNotEmpty,
      timeout: const Duration(minutes: 2),
      what: 'the confirm of the move of $issue to $state taken',
    );
    await pumpUntil(
      tester,
      () => confirm.evaluate().isNotEmpty || pending.evaluate().isEmpty || error.evaluate().isNotEmpty,
      timeout: const Duration(minutes: 2),
      what: 'the planner to save the move of $issue to $state',
    );
  }
  if (error.evaluate().isNotEmpty) {
    fail('the move of $issue to $state was refused: ${tester.widget<Text>(error.first).data}');
  }
}

/// Fills the open Start work wizard toward [target] as the walk orders it: unattended, with the walk's agent and
/// model in each repository; returns on the wizard's review, once it offers its start.
Future<void> fillTheWorkForm(WidgetTester tester, String target) async {
  final unattended = find.byKey(const Key('story-work-mode UNATTENDED'));
  final refused = find.byKey(const Key('story-work-error'));
  final next = find.byKey(const Key('wizard-next'));
  final start = find.byKey(const Key('wizard-start'));
  // Opening the wizard asks the planner for its proposal.
  await pumpUntil(
    tester,
    () => next.evaluate().isNotEmpty || start.evaluate().isNotEmpty || refused.evaluate().isNotEmpty,
    timeout: const Duration(minutes: 2),
    what: 'the proposal of the work',
  );
  if (refused.evaluate().isNotEmpty) fail('the proposal was refused: ${tester.widget<Text>(refused).data}');
  // The wizard's header names the move as "<from> to <target>", alone on its line.
  if (find.textContaining(RegExp(' to ${RegExp.escape(target)}\$')).evaluate().isEmpty &&
      find.byKey(const Key('story-work-target')).evaluate().isNotEmpty) {
    await tester.tap(find.byKey(const Key('story-work-target')));
    await pumpFor(tester);
    await tester.tap(find.text(target).last);
    await pumpFor(tester);
  }
  const prefix = 'story-work-task ';
  final tasks = find.byWidgetPredicate(
    (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith(prefix),
  );
  var agentsSet = false;
  // Each step shows only its own fields: the walk answers what the step shows, then goes on to the next.
  for (var step = 0; start.evaluate().isEmpty; step++) {
    if (step == 8) fail('the wizard did not reach its review in eight steps');
    if (refused.evaluate().isNotEmpty) fail('the wizard refused: ${tester.widget<Text>(refused).data}');
    if (unattended.evaluate().isNotEmpty) {
      await tester.ensureVisible(unattended);
      await tester.tap(unattended);
      await pumpFor(tester);
    }
    if (tasks.evaluate().isNotEmpty) {
      await chooseTheWalkAgent(tester, [
        for (final each in tasks.evaluate()) (each.widget.key! as ValueKey<String>).value.substring(prefix.length),
      ]);
      agentsSet = true;
    }
    await pumpUntil(
      tester,
      () => tester.widget<ButtonStyleButton>(next).onPressed != null || refused.evaluate().isNotEmpty,
      timeout: const Duration(minutes: 1),
      what: 'the wizard to offer its next step',
    );
    if (refused.evaluate().isNotEmpty) continue;
    await tester.ensureVisible(next);
    await tester.tap(next);
    await pumpFor(tester);
  }
  if (!agentsSet) fail('the proposal names no repository to work in');
  if (find.textContaining('Unattended').evaluate().isEmpty) fail('the work is not unattended on the review');
  await pumpUntil(
    tester,
    () => tester.widget<ButtonStyleButton>(start).onPressed != null,
    timeout: const Duration(minutes: 1),
    what: 'the wizard to offer its start',
  );
}

/// Sets the walk's agent and model as the main agent of each of [repositories] in the wizard's Who step.
Future<void> chooseTheWalkAgent(WidgetTester tester, List<String> repositories) async {
  for (final repository in repositories) {
    final agent = find.byKey(Key('story-work-main-agent $repository'));
    // A repository's choices show once its block is open.
    if (agent.evaluate().isEmpty) {
      final open = find.byKey(Key('story-work-open $repository'));
      await tester.ensureVisible(open);
      await tester.tap(open);
      await pumpFor(tester);
    }
    await tester.ensureVisible(agent);
    await tester.tap(agent);
    await pumpFor(tester);
    final choice = find.byKey(ValueKey<String>('start-agent-choice ${Walk.agent}'));
    await tester.tap(choice.evaluate().isNotEmpty ? choice.last : find.text(Walk.agent).last);
    await pumpFor(tester);
    final model = find.byKey(Key('story-work-main-model $repository'));
    await tester.ensureVisible(model);
    await tester.enterText(model, Walk.model);
    await pumpFor(tester);
  }
}

/// The probe's read that an issue stands in [state] on the board, as the planner's API answers it.
Future<void> theIssueStandsIn(String issue, String state) => probe(['issue-state', issue, state]);
