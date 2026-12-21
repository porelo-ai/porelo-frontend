import 'authorizations.dart';
import 'clearance.dart';
import 'holds.dart';
import 'start.dart';
import 'subtrees.dart';
import 'task_output.dart';
import 'task_sources.dart';
import 'wire.dart';

/// What became of a stop or a removal.
///
/// **Not an enum, deliberately.** The contract says adding a value is not a breaking change and
/// that a client must render one it does not recognize rather than fail on it. A Dart enum with
/// no fallback case is precisely how that rule gets broken - it would look correct until a
/// routine backend release. So this carries the raw name, compares by it, and tells the caller
/// whether it is one of the values this build knows.
class Outcome {
  /// The name exactly as the backend sent it.
  final String name;

  /// Constructor with the wire value.
  const Outcome(this.name);

  /// The name is not a task Porelo created, so nothing was touched.
  static const notATask = Outcome('NOT_A_TASK');

  /// There was nothing of the task to stop.
  static const nothingToStop = Outcome('NOTHING_TO_STOP');

  /// The task was stopped and kept, workspace and all.
  static const stopped = Outcome('STOPPED');

  /// The task holds work that never reached the gate, so nothing was touched.
  static const holdsWork = Outcome('HOLDS_WORK');

  /// Nothing could say whether the task holds work, so it was left as it was.
  static const nothingKnows = Outcome('NOTHING_KNOWS');

  /// The task is already down, so what it holds cannot be read out of it to rescue.
  static const rescueNeedsItRunning = Outcome('RESCUE_NEEDS_IT_RUNNING');

  /// Rescuing what the task held failed, so nothing was removed.
  static const rescueFailed = Outcome('RESCUE_FAILED');

  /// The task was removed.
  static const removed = Outcome('REMOVED');

  /// The task is still running, so nothing was removed.
  static const stillRunning = Outcome('STILL_RUNNING');

  /// Every value this build was written against.
  static const known = <Outcome>[
    notATask,
    nothingToStop,
    stopped,
    holdsWork,
    nothingKnows,
    rescueNeedsItRunning,
    rescueFailed,
    removed,
    stillRunning,
  ];

  /// Whether this build knows what this value means.
  ///
  /// An interface should still show an unknown one - the backend chose to send it - but it cannot
  /// claim to explain it.
  bool get isKnown => known.contains(this);

  /// The value as a phrase, for a person: `holds work`, and an unknown value lowercased rather
  /// than hidden.
  String get label => name.toLowerCase().replaceAll('_', ' ');

  @override
  bool operator ==(Object other) => other is Outcome && other.name == name;

  @override
  int get hashCode => name.hashCode;

  @override
  String toString() => name;
}

/// What the work is doing, beside — never instead of — the runtime's own words.
///
/// Deliberately not a Dart enum, by the same rule as [Outcome]: adding a value is not a breaking
/// change, so a closed enum is a client that breaks on a routine release.
class Activity {
  /// Constructor taking the name as the contract spells it.
  const Activity(this.name);

  /// The value as it came.
  final String name;

  /// Its container is not up. Stopped, finished or killed — all three.
  static const dead = Activity('DEAD');

  /// Waiting for a person to answer something. **Said by whatever asked**, never guessed from how
  /// long it has been quiet. [Task.waitingFor] says what about.
  static const waiting = Activity('WAITING');

  /// Producing output.
  static const working = Activity('WORKING');

  /// Up, producing nothing, and not waiting for anybody as far as anything can tell.
  static const idle = Activity('IDLE');

  /// Attached, and its agent's screen shows it at its prompt, by the agent's own declaration of rest. **Not idle**,
  /// which is a guess from a quiet log: this is read, so it is never shown as one.
  static const atRest = Activity('AT_REST');

  /// Its agent has ended, whatever else the container does: [Task.agentEnded] says how. It
  /// wins over working and idle, which an ended agent's container can still look like.
  static const ended = Activity('ENDED');

  /// Its agent said its work is done, and it rests: stopped, or up and producing nothing. It waits on nobody, and it
  /// is not running work, whether or not its container is up.
  static const done = Activity('DONE');

  /// Up, and nothing on this side can see what it is doing.
  ///
  /// The normal answer for a task somebody attached a terminal to: its work goes to that terminal
  /// and not to anything the daemon reads. **Never render this as idle** — a state that is
  /// silently wrong is worse than one that says it does not know.
  static const unknown = Activity('UNKNOWN');

  /// The values this build knows. Not a validation list.
  static const known = <Activity>[done, dead, waiting, working, idle, atRest, ended, unknown];

  /// Whether this build knows what it means.
  bool get recognized => known.any((value) => value.name == name);

  /// Words for a person, unrecognized values included.
  String get label => switch (name) {
    'DONE' => 'done',
    'DEAD' => 'not running',
    'WAITING' => 'waiting',
    'WORKING' => 'working',
    'IDLE' => 'idle',
    'AT_REST' => 'at rest',
    'ENDED' => 'its agent ended',
    'UNKNOWN' => 'cannot be seen',
    '' => 'not recorded',
    _ => name.toLowerCase().replaceAll('_', ' '),
  };

  @override
  bool operator ==(Object other) => other is Activity && other.name == name;

  @override
  int get hashCode => name.hashCode;

  @override
  String toString() => name;
}

/// One task on the machine, running or not.
class Task {
  /// Container name, which every other call takes.
  ///
  /// **The identity.** It is what `Start`, `Stop`, `Tail` and every other call are given, and
  /// what the gate ref, the workspace and the log files are built from. Nothing moves it.
  final String name;

  /// Its name within the project, which is what `Start` takes; [name] is the container it made.
  ///
  /// **Carried, never cut from [name]**: the two are related by a rule Porelo owns and changes.
  final String task;

  /// A caption somebody set, or empty.
  ///
  /// **Beside the identity, never instead of it.** Empty is the ordinary state — every task has
  /// none until somebody types one — and a task with none shows its real name. Renaming was asked
  /// for and is not what anybody wanted: it would move a gate ref with unreviewed pushes behind
  /// it.
  final String label;

  /// Whether its commits are signed by a key of its own, certified by a person.
  final bool certified;

  /// When that certificate ends; null where the machine does not say.
  final DateTime? certifiedUntil;

  /// Project it belongs to, or empty when nothing recorded one.
  final String project;

  /// `offline`, `guarded`, `online`, or empty.
  final String securityClass;

  /// The container runtime's own words. **Free text for a person; never parse it.**
  final String state;

  /// Whether the runtime says it is up.
  final bool running;

  /// How many recorded helper processes are alive.
  ///
  /// A container that is up with no helpers has lost its gate or its clearance watcher, which is
  /// not the same thing as a healthy task.
  final int helpers;

  /// Which agent is running in it, by the name `Agents` reports. Empty when nothing recorded one.
  final String agent;

  /// The provider its agent was brokered to, by the name `Providers` reports. Empty when it was
  /// brokered to none, or a Porelo that did not record it started the task.
  final String provider;

  /// How somebody is meant to be involved.
  final Mode mode;

  /// What an unattended task was asked to do. Kept after it has finished.
  final String prompt;

  /// The ref its work goes to, such as `refs/porelo/incoming/shell`.
  final String branch;

  /// The branch its work goes to at the forge, or empty when none is reported.
  final String forgeBranch;

  /// When the **current** state began, ISO-8601.
  ///
  /// Empty when the runtime cannot say — a container created and never started answers a zero
  /// time, which renders as a date centuries out. Compute "idle for forty minutes" from this and
  /// never from [state].
  final String since;

  /// What the work is doing, beside [state].
  final Activity activity;

  /// When the task log was last written, ISO-8601; empty without a write, null when not reported.
  final String? lastWrote;

  /// Messages waiting in this task's inbox, including ended or stopped work; null when not reported.
  final int? inboxWaiting;

  /// The conversation its start named, a plan's being `plan-<its id>`; null for a task that stands alone.
  final String? conversation;

  /// What is enforcing this task's egress: `prompt`, `allow`, `deny` or `off`.
  ///
  /// Empty when nothing recorded it, which is every task started before the field existed —
  /// render the absence rather than guessing `prompt`.
  ///
  /// **`off` is the one to mark wherever the task appears.** Nothing asks and nothing is refused:
  /// the firewall is loaded and no decision is ever put to anybody. Somebody chose that
  /// deliberately, and showing such a run like any other hides the choice.
  final String clearance;

  /// Whether nothing will ever be asked about what this task reaches.
  bool get unenforced => clearance == 'off';

  /// What it is waiting to be told, when [activity] is `WAITING`. A destination, such as
  /// `api.example.test:443`.
  final String waitingFor;

  /// Whether this task's own work is waiting at the gate: `1` when it is, `0` otherwise.
  ///
  /// **An `online` task answers `0`, and that is not a smaller number** — its ref is
  /// `refs/heads/<task>` and nothing is ever reviewed, so it is a question the class does not
  /// have. [hasWorkWaiting] and [atTheGate] ask [online] first, whatever this says.
  ///
  /// Answered here rather than joined, because there is no join to make: [name] is a *container*
  /// name and `PendingPush.name` is a *task* name, and several containers over time share one
  /// ref. Anything lined up from the two would be right for at most one of them. Porelo offered
  /// the field the other way round, went to build it, and withdrew it for that reason.
  final int waiting;

  /// Whether this task's own work is waiting for somebody to review it. Never in an [online] project, whatever
  /// [waiting] says: nothing is reviewed there, so no row, count or words of the gate are derived from it. A push
  /// its gate's `Pending` still lists is said from that, not from here.
  bool get hasWorkWaiting => waiting > 0 && !online;

  /// Whether its latest run is over, by the machine's word: a restarted task keeps its old [agentEnded], so that
  /// alone says nothing of the run now.
  bool get runEnded => activity == Activity.ended || activity == Activity.done || activity == Activity.dead || !running;

  /// Whether it belongs to an `online` project, as the machine says: an empty or unknown class is not one.
  bool get online => securityClass == 'online';

  /// Whether it is running work: its container up, and its agent has neither said its work is done nor ended.
  bool get runningWork => running && activity != Activity.done && activity != Activity.ended;

  /// What `Start` would do to it, without doing it. Empty from a daemon too old to say.
  final StartAction startAction;

  /// Which refusal, when [startAction] is one: what is not ready, or the task an old name
  /// belonged to. Empty otherwise.
  final String startDetail;

  /// Whether a restart of its machine took it down and starting it brings it back whole: a `RESUME`
  /// that says why, or a `NEEDS_VAULT` that does, because its tokens wait in a locked vault
  /// (measured on Porelo 200). Before Porelo brought such tasks back, neither carried a reason.
  bool get takenDownByARestart =>
      !running &&
      (startAction == StartAction.resume || startAction == StartAction.needsVault) &&
      startDetail.isNotEmpty;

  /// The daemon's text for its current start step and wait; empty when it reports no phase.
  final String phase;

  /// Which of its project's repositories it works in. **Empty is the project's own**:
  /// a container created before Porelo said so, never an unknown one.
  final String repository;

  /// The authorizations its credentials use, by entry: who granted each, and when. Never a token.
  final Map<String, Authorization> grants;

  /// The credentials it holds, the project's and those its start added: a vault entry's name to
  /// the destination or provider it is for. Never a token. Empty from a machine that does not say.
  final Map<String, String> credentials;

  /// What to say about this task's own work at the gate.
  ///
  /// Three answers, not two. **An `online` task's push passes through its gate to the forge, and
  /// nothing is ever reviewed**, so *"nothing of its own is waiting"* would imply that something
  /// could be.
  String get atTheGate => hasWorkWaiting
      ? 'its own work is waiting for review'
      : online
      ? 'nothing is reviewed in an online project'
      : 'nothing of its own is waiting';

  /// When the current state began, or null when the runtime could not say.
  DateTime? get startedAt => since.isEmpty ? null : DateTime.tryParse(since);

  /// What a client shows for it, as the machine composes it: the name given at its start, else its short name,
  /// else the container's name; null from a machine that does not say. **Never what a call takes**: that is [name].
  final String? display;

  /// Its name within the project, under the name other clients' rows read (`pi`); null from a machine that does not
  /// say.
  final String? short;

  /// The name its start was given by the person or the task that started it, `""` where the start took its name
  /// from the repository or numbered it; null from a machine that does not say.
  final String? named;

  /// The model it runs on, as its start settled it, `""` where it runs its agent's own default, and **null from a
  /// machine that does not say**, which is not the agent's default.
  final String? model;

  /// What a person is shown for [model], as the file that named it gives it (`Opus 5.5`), shown as it comes; null or
  /// empty where none is given.
  final String? modelLabel;

  /// Where [model] came from (`start`, `repository`, `project`, `agent`, or one this build does not know), kept as
  /// said; null from a machine that does not say, and empty where nothing recorded it.
  final String? modelFrom;

  /// What to call it for a person: the caption somebody set, else what the machine says a client shows, else, from
  /// a machine that does not say, [name] as before. **Never what a call takes**: that is [name].
  String get shown {
    if (label.isNotEmpty) return label;
    if (display case final display? when display.isNotEmpty) return display;
    return name;
  }

  /// Its agent, model and provider in one line (`Claude Code · Opus 5.5 via anthropic, from the repository`), with
  /// [agentLabel] the agent's own name; null where the machine does not say which model it runs.
  String? modelLine(String agentLabel) {
    final model = this.model;
    if (model == null) return null;
    final who = agentLabel.isNotEmpty ? agentLabel : agent;
    final via = provider.isEmpty ? '' : ' via $provider';
    if (model.isEmpty) return '$who · its own default model$via';
    final label = modelLabel;
    final whence = switch (modelFrom) {
      null || '' || 'agent' => '',
      'repository' => ', from the repository',
      'project' => ', from the project',
      'start' => ', named at its start',
      final other => ', from $other',
    };
    return '$who · ${label != null && label.isNotEmpty ? label : model}$via$whence';
  }

  /// Constructor taking every field.
  const Task({
    required this.name,
    this.label = '',
    this.display,
    this.short,
    this.named,
    this.model,
    this.modelLabel,
    this.modelFrom,
    this.certified = false,
    this.certifiedUntil,
    required this.project,
    required this.securityClass,
    required this.state,
    required this.running,
    required this.helpers,
    this.agent = '',
    this.provider = '',
    this.mode = const Mode(''),
    this.prompt = '',
    this.branch = '',
    this.forgeBranch = '',
    this.since = '',
    this.activity = const Activity(''),
    this.lastWrote,
    this.inboxWaiting,
    this.conversation,
    this.waitingFor = '',
    this.clearance = '',
    this.waiting = 0,
    this.task = '',
    this.startAction = const StartAction(''),
    this.startDetail = '',
    this.phase = '',
    this.repository = '',
    this.credentials = const <String, String>{},
    this.grants = const <String, Authorization>{},
    this.agentEnded,
    this.ended,
    this.result,
    this.run,
    this.place,
    this.callerKey = '',
    this.afterRestart,
    this.afterRestartWhy = '',
    this.landed,
    this.reports,
    this.workspace,
    this.rights,
    this.readLanded,
    this.projectServices,
    this.handInLimit,
    this.files,
    this.builds,
    this.buildReader,
    this.buildProblem,
    this.buildsCredential,
    this.sources,
    this.sourcesUnread = false,
    this.built,
    this.checkoutMade,
    this.noAgent = false,
  });

  /// Whether it was started without an agent, so only a shell is ever attached to it; false where the machine does not
  /// say, as every task started before the field existed ran its agent.
  final bool noAgent;

  /// How its agent ended, or null while it has not or the machine does not say.
  final AgentEnded? agentEnded;

  /// How the task itself said its work ended, else how its run failed; null where Porelo records neither.
  final TaskEnd? ended;

  /// The result file it was asked to hand back and how it stands now, also where no agent end is recorded (an attended
  /// session that was left); null where none was asked or the machine does not say.
  final TaskResult? result;

  /// The container this task is, which tells its hand-in record from that of a later task with the
  /// same name. Null from a machine that does not say.
  final String? run;

  /// Where its current or last run works; null where the machine records none or said it in a shape not read here.
  final RunPlace? place;

  /// The key its starter gave Start, kept from the task's creation; empty where none was given or the machine keeps
  /// none.
  final String callerKey;

  /// What became of it after a restart of its host took it down; null for a task no restart took, or from a machine that
  /// does not say.
  final AfterRestart? afterRestart;

  /// Why it is [AfterRestart.waiting] or [AfterRestart.notBack], in the machine's words; empty otherwise.
  final String afterRestartWhy;

  /// Each branch its work was forwarded to, as Porelo gives it (`branch`, `ref`, `remote`, `commit`), to be passed on
  /// unchanged: empty while the work waits at the gate, and null from a machine that does not say.
  final List<Map<String, dynamic>>? landed;

  /// The sequence number of the last report it made, which `Reports` reads; 0 where it made none. **Null is not 0**: a
  /// machine that does not say cannot say whether it made any.
  final int? reports;

  /// The kind of workspace the machine recorded for it, in the machine's word: `own`, `foreign` (another task's work,
  /// named by [place]), `readOnly`, `allRepositories` or `none`, or a word this build does not know, kept as it came.
  /// **Null is not own work**: the machine did not say.
  final String? workspace;

  /// The rights it was started with, in the machine's words, one this build does not know kept as it came. **Null is
  /// neither none nor the default set**: the machine did not say, while an empty list is a task holding no right.
  final List<String>? rights;

  /// The tasks whose landed work it reads beside its own workspace; null where the machine did not say.
  final List<String>? readLanded;

  /// Whether it holds the project's services; null where the machine did not say.
  final bool? projectServices;

  /// Whether it may push to its gate: true or false by its [rights], and null where the machine did not say them.
  bool? get mayPush => rights?.contains('push');

  /// The bytes one file handed to this task may have. Null from a machine without hand-in, which
  /// is no limit of zero.
  final int? handInLimit;

  /// What the task has been handed, oldest first. **Null is not empty**: a machine without hand-in
  /// cannot say, and a person must not read that as *nothing was handed in*.
  final List<HandedFile>? files;

  /// The builds of what this task pushed, newest first. **Null is not empty**: a machine without
  /// them cannot say, which is not *nothing was built*.
  final List<Build>? builds;

  /// The forge whose builds of this task's pushes are followed, `""` when none are; null from a
  /// machine that cannot say.
  final String? buildReader;

  /// Why the named reader does not follow them, `""` while it does; null from a machine that cannot
  /// say.
  final String? buildProblem;

  /// The credential this task's start found missing on its machine, so its builds are not followed: what to run
  /// there, and what it takes after (`restart`: only its next start follows them). [buildProblem] keeps the
  /// sentence. Null where nothing is missing, and from a machine or a record older than the field.
  final MissingCredential? buildsCredential;

  /// The repositories its checkout holds as directories, each with its last release and its builds; empty for a task on
  /// one repository. Null from a machine that does not say, and where [sourcesUnread].
  final List<TaskSource>? sources;

  /// Whether the machine sent its repositories in a shape that cannot be read whole: not one repository, and not none.
  final bool sourcesUnread;

  /// Whether the work of a task with [sources] counts as built, in the machine's word: `pending`, `success`, `failure`,
  /// or one this build does not know. **Null is not passed**: the machine did not say.
  final String? built;

  /// The checkout Porelo made for it; null where it works in one of the person's.
  final MadeCheckout? checkoutMade;

  /// Whether it works on repositories that each get their own push and build.
  bool get onSeveralRepositories => sourcesUnread || (sources?.isNotEmpty ?? false);

  /// Reads one from a reply.
  factory Task.from(Map<String, dynamic> map) => Task(
    name: wireString(map, 'name'),
    label: wireString(map, 'label'),
    display: map['display'] is String ? map['display'] as String : null,
    short: map['short'] is String ? map['short'] as String : null,
    named: map['named'] is String ? map['named'] as String : null,
    model: map['model'] is String ? map['model'] as String : null,
    modelLabel: map['modelLabel'] is String ? map['modelLabel'] as String : null,
    modelFrom: map['modelFrom'] is String ? map['modelFrom'] as String : null,
    certified: map['certified'] == true,
    certifiedUntil: DateTime.tryParse(wireString(map, 'certifiedUntil'))?.toUtc(),
    project: wireString(map, 'project'),
    securityClass: wireString(map, 'securityClass'),
    state: wireString(map, 'state'),
    running: map['running'] == true,
    helpers: wireInt(map, 'helpers'),
    // A task started before these fields existed answers empty for all of them. That is an
    // absence to render, not an error.
    agent: wireString(map, 'agent'),
    provider: wireString(map, 'provider'),
    mode: Mode(wireString(map, 'mode')),
    prompt: wireString(map, 'prompt'),
    branch: wireString(map, 'branch'),
    forgeBranch: wireString(map, 'forgeBranch'),
    since: wireString(map, 'since'),
    activity: Activity(wireString(map, 'activity')),
    lastWrote: map['lastWrote'] is String ? map['lastWrote'] as String : null,
    inboxWaiting: map['inboxWaiting'] is int && (map['inboxWaiting'] as int) >= 0 ? map['inboxWaiting'] as int : null,
    conversation: wireOptional(map, 'conversation'),
    waitingFor: wireString(map, 'waitingFor'),
    clearance: wireString(map, 'clearance'),
    waiting: wireInt(map, 'waiting'),
    task: wireString(map, 'task'),
    startAction: StartAction(wireString(map, 'startAction')),
    startDetail: wireString(map, 'startDetail'),
    phase: wireString(map, 'phase'),
    repository: wireString(map, 'repository'),
    credentials: wireStringMap(map, 'credentials'),
    grants: Authorization.allIn(map, 'grants'),
    result: map['result'] is Map<String, dynamic> ? TaskResult.from(map['result'] as Map<String, dynamic>) : null,
    agentEnded: map['agentEnded'] is Map<String, dynamic>
        ? AgentEnded.from(map['agentEnded'] as Map<String, dynamic>)
        : null,
    ended: map['ended'] is Map<String, dynamic> ? TaskEnd.from(map['ended'] as Map<String, dynamic>) : null,
    run: map['run'] is String ? map['run'] as String : null,
    place: map['place'] is Map<String, dynamic> ? RunPlace.from(map['place'] as Map<String, dynamic>) : null,
    callerKey: wireString(map, 'callerKey'),
    afterRestart: map['afterRestart'] is String && (map['afterRestart'] as String).isNotEmpty
        ? AfterRestart(map['afterRestart'] as String)
        : null,
    afterRestartWhy: wireString(map, 'afterRestartWhy'),
    landed: map['landed'] is List
        ? List.unmodifiable(
            (map['landed'] as List).whereType<Map<String, dynamic>>().map(Map<String, dynamic>.unmodifiable),
          )
        : null,
    reports: map['reports'] is int && (map['reports'] as int) >= 0 ? map['reports'] as int : null,
    workspace: map['workspace'] is String ? map['workspace'] as String : null,
    rights: _namesOrNull(map['rights']),
    readLanded: _namesOrNull(map['readLanded']),
    projectServices: map['projectServices'] is bool ? map['projectServices'] as bool : null,
    handInLimit: map['handInLimit'] is num ? (map['handInLimit'] as num).toInt() : null,
    files: map['files'] is List
        ? (map['files'] as List).whereType<Map<String, dynamic>>().map(HandedFile.from).toList()
        : null,
    builds: map['builds'] is List
        ? (map['builds'] as List).whereType<Map<String, dynamic>>().map(Build.from).toList()
        : null,
    buildReader: map['buildReader'] is String ? map['buildReader'] as String : null,
    buildProblem: map['buildProblem'] is String ? map['buildProblem'] as String : null,
    buildsCredential: map['buildsCredential'] is Map<String, dynamic>
        ? MissingCredential.from(map['buildsCredential'] as Map<String, dynamic>)
        : null,
    sources: TaskSource.listOf(map['sources']),
    sourcesUnread: map['sources'] != null && TaskSource.listOf(map['sources']) == null,
    built: map['built'] is String ? map['built'] as String : null,
    checkoutMade: MadeCheckout.read(map['checkoutMade']),
    noAgent: map['noAgent'] == true,
  );
}

/// A list of names as the machine sent it, or null where it sent no list: an entry that is no string makes the whole
/// list unsaid, since a list read short would show a task holding fewer rights than it does.
List<String>? _namesOrNull(Object? value) =>
    value is List && value.every((each) => each is String) ? List<String>.unmodifiable(value.cast<String>()) : null;

/// The build of one commit a task pushed, as the machine follows it at the forge.
class Build {
  /// The commit that was pushed.
  final String commit;

  /// `queued`, `running`, `success`, `failure`, `cancelled`, `none` (a push the forge will not build) or `unknown`;
  /// a string, so a value added later renders rather than throws.
  final String verdict;

  /// Every job the forge reported, once the verdict is `failure` or final; empty before.
  final List<BuildJob> jobs;

  /// When the verdict last changed, as the machine wrote it.
  final String since;

  /// Why it is `unknown`, or what more the forge said; empty otherwise.
  final String detail;

  /// Each run of a workflow for the commit, with its own state, also while queued or running; null
  /// from a machine older than the field, or where its answer could not be read as runs, which is
  /// not *no run*.
  final List<BuildRun>? runs;

  /// Constructor taking every field.
  const Build({
    required this.commit,
    required this.verdict,
    this.jobs = const <BuildJob>[],
    this.since = '',
    this.detail = '',
    this.runs,
  });

  /// Reads one from a reply.
  factory Build.from(Map<String, dynamic> map) => Build(
    commit: wireString(map, 'commit'),
    verdict: wireString(map, 'verdict'),
    jobs: wireList(map, 'jobs').map(BuildJob.from).toList(),
    since: wireString(map, 'since'),
    detail: wireString(map, 'detail'),
    runs: _runs(map['runs']),
  );

  /// The runs as the machine listed them, or null where it listed none this can read: one entry that
  /// is no run makes the whole list unread, never a shorter list that could read as all passed.
  static List<BuildRun>? _runs(Object? value) {
    if (value is! List || value.any((each) => each is! Map<String, dynamic>)) return null;
    return value.cast<Map<String, dynamic>>().map(BuildRun.from).toList();
  }

  /// The commit as people read it: its first twelve characters.
  String get short => commit.length > 12 ? commit.substring(0, 12) : commit;

  /// Whether the forge is still working on it, so no job is listed yet.
  bool get underway => verdict == 'queued' || verdict == 'running';
}

/// One run of a workflow for a commit, as the forge names it.
class BuildRun {
  /// The workflow, as the forge spells it.
  final String name;

  /// What became of it, or its state while it is not finished, lower case as the forge says it:
  /// `success`, `failure`, ..., `queued`, `in_progress`; a string, so one added later renders.
  final String result;

  /// Constructor taking every field.
  const BuildRun({required this.name, required this.result});

  /// Reads one from a reply.
  factory BuildRun.from(Map<String, dynamic> map) =>
      BuildRun(name: wireString(map, 'name'), result: wireString(map, 'result'));
}

/// One job of a build, as the forge names it.
class BuildJob {
  /// Workflow and job, as the forge spells them.
  final String name;

  /// What became of it, or its state while it runs, lower case as the forge says it.
  final String result;

  /// Its log's name in `/porelo/files`, or empty when none of it was delivered.
  final String log;

  /// Constructor taking every field.
  const BuildJob({required this.name, required this.result, this.log = ''});

  /// Reads one from a reply.
  factory BuildJob.from(Map<String, dynamic> map) =>
      BuildJob(name: wireString(map, 'name'), result: wireString(map, 'result'), log: wireString(map, 'log'));
}

/// What a task used, as far as its agent's requests reported it.
class Usage {
  /// Constructor taking every field.
  const Usage({required this.state, required this.totals});

  /// Reads one from a reply, its groups left out: only the totals are shown here.
  factory Usage.from(Map<String, dynamic> map) =>
      Usage(state: wireString(map, 'state'), totals: UsageTotals.from(wireObject(map, 'totals')));

  /// `available`, `absent` or `unreadable`.
  final String state;

  /// The whole task's counts.
  final UsageTotals totals;

  /// The counts, or null where the machine has no record to read.
  UsageTotals? get read => state == 'available' ? totals : null;
}

/// One group's reported counts, each kind of token apart.
///
/// [input] is without the cache in every format, and [cacheRead] and [cacheWrite] are apart from it. [output] holds
/// the reasoning in every format and [reasoning] is the part of it a format names, so a sum never adds both.
class UsageTotals {
  /// Constructor taking every kind.
  const UsageTotals({
    required this.input,
    required this.cacheRead,
    required this.cacheWrite,
    required this.output,
    required this.reasoning,
  });

  /// Reads one from a reply.
  factory UsageTotals.from(Map<String, dynamic> map) => UsageTotals(
    input: UsageCount.from(wireObject(map, 'input')),
    cacheRead: UsageCount.from(wireObject(map, 'cacheRead')),
    cacheWrite: UsageCount.from(wireObject(map, 'cacheWrite')),
    output: UsageCount.from(wireObject(map, 'output')),
    reasoning: UsageCount.from(wireObject(map, 'reasoning')),
  );

  /// The input not read from the cache.
  final UsageCount input;

  /// The input read from the cache.
  final UsageCount cacheRead;

  /// The input written to the cache.
  final UsageCount cacheWrite;

  /// The output, reasoning within it.
  final UsageCount output;

  /// The part of [output] a format names as reasoning.
  final UsageCount reasoning;

  /// Whether the input or output counted is a lower bound, as some reply left it out; a kind nothing counted bounds
  /// nothing.
  ///
  /// Every format reports both. Only those two are asked: a format that never names reasoning or a cache write leaves
  /// no gap, though a machine may count its requests as missing them.
  bool get partly => _bounds(input) || _bounds(output);

  static bool _bounds(UsageCount count) => count.tokens != null && count.missing > 0;
}

/// One kind of token: how many were reported, and by how many requests they were not.
class UsageCount {
  /// Constructor taking both.
  const UsageCount({required this.tokens, required this.missing});

  /// Reads one from a reply.
  factory UsageCount.from(Map<String, dynamic> map) =>
      UsageCount(tokens: map['tokens'] is int ? map['tokens'] as int : null, missing: wireInt(map, 'missing'));

  /// The tokens reported, or null where none was.
  final int? tokens;

  /// The requests that reported no value.
  final int missing;
}

/// How a task's result file stood when the task ended.
enum ResultState {
  /// Taken and kept; `Result` answers its content.
  handed,

  /// The task wrote no such file.
  missing,

  /// Past the machine's bound, 1 MiB.
  tooLarge,

  /// Not readable, or not UTF-8 text.
  unreadable,

  /// A state this window does not know; never taken for handed.
  unknown;

  /// Reads the word the machine answers.
  static ResultState of(String word) => switch (word) {
    'handed' => handed,
    'missing' => missing,
    'too-large' => tooLarge,
    'unreadable' => unreadable,
    _ => unknown,
  };
}

/// A task's result file: its name, how it stood, its size and, asked with `Result`, its content.
class TaskResult {
  /// Constructor taking every field.
  const TaskResult({required this.name, required this.state, this.bytes = 0, this.content});

  /// Reads one from a reply.
  factory TaskResult.from(Map<String, dynamic> map) => TaskResult(
    name: wireString(map, 'name'),
    state: ResultState.of(wireString(map, 'state')),
    bytes: wireInt(map, 'bytes'),
    content: map['content'] is String ? map['content'] as String : null,
  );

  /// The file's name, with no directory.
  final String name;

  /// How it stood at the task's end.
  final ResultState state;

  /// Its size in bytes.
  final int bytes;

  /// Its text, where `Result` answered it; null in a task's end, which names the file only.
  final String? content;
}

/// Something a task reported back to whoever started it. **Its kind and text are the task's agent's own**, passed
/// through Porelo unread.
class TaskReport {
  /// Constructor taking every field.
  const TaskReport({required this.seq, required this.kind, required this.text, this.at = ''});

  /// Reads one from a `Reports` answer; one without a positive sequence number or without its kind and text is no
  /// report Porelo sends.
  factory TaskReport.from(Object? entry) {
    if (entry case {'seq': final int seq, 'kind': final String kind, 'text': final String text} when seq > 0) {
      final at = entry['at'];
      return TaskReport(seq: seq, kind: kind, text: text, at: at is String ? at : '');
    }
    throw const FormatException('Reports answered a report without its number, kind and text');
  }

  /// The task's own sequence, 1, 2, ...; never reused.
  final int seq;

  /// The one line the starter's brief asked for.
  final String kind;

  /// Its text; it may hold line breaks.
  final String text;

  /// When the machine kept it, ISO-8601 UTC.
  final String at;
}

/// The most reports one task may make, as Porelo bounds them.
const mostReportsOfATask = 100;

/// One page of a task's reports, oldest first.
class TaskReports {
  /// Constructor taking every field.
  const TaskReports({required this.reports, required this.last, required this.more});

  /// Reads a `Reports` answer, refusing one that does not hold its shape rather than reading it as no reports.
  factory TaskReports.from(Map<String, dynamic> map) {
    if (map case {'reports': final List<dynamic> reports, 'last': final int last, 'more': final bool more}
        when last >= 0 && !(more && reports.isEmpty) && reports.length <= mostReportsOfATask) {
      final read = List<TaskReport>.unmodifiable(reports.map(TaskReport.from));
      for (final (index, report) in read.indexed) {
        if (report.seq > last || index > 0 && report.seq <= read[index - 1].seq) {
          throw const FormatException('Reports answered reports out of order or past its last number');
        }
      }
      return TaskReports(reports: read, last: last, more: more);
    }
    throw const FormatException('Reports answered without its reports, last number and more');
  }

  /// The reports on this page.
  final List<TaskReport> reports;

  /// The number of the task's last report.
  final int last;

  /// Whether reports after this page were left out, to be read on.
  final bool more;
}

/// The kinds of picture Porelo keeps a task's drafts as; a kind outside them is shown by its name and never opened.
const draftKinds = {'png', 'jpeg', 'webp', 'gif', 'svg'};

/// The most bytes one draft may have, as Porelo bounds `limits.shown_bytes`: a draft said to be larger is not read.
const mostDraftBytes = 32 * 1024 * 1024;

/// One picture a task showed its person, as `Shown` names it. **Porelo's copy, by Porelo's number**: [name] is the
/// task's own words, display text only, and never a file name or a link.
class ShownDraft {
  /// Constructor taking every field.
  const ShownDraft({
    required this.number,
    required this.kind,
    required this.size,
    required this.sha256,
    this.at = '',
    this.width,
    this.height,
    this.name = '',
    this.dropped = false,
  });

  /// Reads one `Shown` answer, refusing one without its number, kind, size and digest rather than listing a draft
  /// nobody could check.
  factory ShownDraft.from(Map<String, dynamic> map) {
    if (map
        case {
          'number': final int number,
          'kind': final String kind,
          'size': final int size,
          'sha256': final String sha256,
        }
        when number > 0 && size >= 0 && _sha256.hasMatch(sha256)) {
      int? positive(String field) => switch (map[field]) {
        final int value when value > 0 => value,
        _ => null,
      };
      return ShownDraft(
        number: number,
        kind: kind,
        size: size,
        sha256: sha256.toLowerCase(),
        at: map['at'] is String ? map['at'] as String : '',
        width: positive('width'),
        height: positive('height'),
        name: map['name'] is String ? map['name'] as String : '',
        dropped: map['dropped'] == true,
      );
    }
    throw const FormatException('Shown answered a draft without its number, kind, size and sha256');
  }

  static final _sha256 = RegExp(r'^[0-9a-fA-F]{64}$');

  /// The task's own sequence, 1, 2, ...; never reused.
  final int number;

  /// png, jpeg, webp, gif or svg, as Porelo checked the bytes; another is passed on as the machine named it.
  final String kind;

  /// Its size in bytes.
  final int size;

  /// The SHA-256 of its bytes, lowercase hex: what a copy fetched is checked against.
  final String sha256;

  /// When the machine kept it, ISO-8601 UTC; empty where it did not say.
  final String at;

  /// Its width in pixels, where the machine knows it.
  final int? width;

  /// Its height in pixels, where the machine knows it.
  final int? height;

  /// The name the task gave it, display text only.
  final String name;

  /// Whether this answer says the draft was pushed out and is gone.
  final bool dropped;

  /// Whether the window draws and opens this kind.
  bool get known => draftKinds.contains(kind);
}

/// One answer of `Shown`: the first holds every draft the machine keeps, oldest first; each later one what changed.
class ShownChange {
  /// Constructor taking every field.
  const ShownChange({required this.drafts, required this.whole});

  /// Reads one `Shown` answer; [whole] says whether it is the first, which holds every kept draft.
  factory ShownChange.from(Map<String, dynamic> map, {required bool whole}) {
    if (map case {'drafts': final List<dynamic> drafts}) {
      return ShownChange(
        drafts: List<ShownDraft>.unmodifiable(
          drafts.map(
            (draft) => draft is Map<String, dynamic>
                ? ShownDraft.from(draft)
                : throw const FormatException('Shown answered a draft that is no record'),
          ),
        ),
        whole: whole,
      );
    }
    throw const FormatException('Shown answered without its drafts');
  }

  /// The drafts this answer names, oldest first.
  final List<ShownDraft> drafts;

  /// Whether this is the first answer, which holds every draft the machine keeps.
  final bool whole;
}

/// How a task's work ended, as Porelo answers it on the task's row: the task's own declaration (`DONE`, or `BLOCKED`
/// with its reason), else `FAILED` with the run's error.
///
/// [outcome] stays Porelo's word, so one this build does not know is passed on, never dropped or mapped.
class TaskEnd {
  /// Constructor taking every field.
  const TaskEnd({required this.outcome, this.why = '', this.at = ''});

  /// Reads one from a reply, field by field.
  factory TaskEnd.from(Map<String, dynamic> map) =>
      TaskEnd(outcome: wireString(map, 'outcome'), why: wireString(map, 'why'), at: wireString(map, 'at'));

  /// `DONE`, `BLOCKED`, `FAILED`, or a word this build does not know; empty where the machine named none.
  final String outcome;

  /// The reason the task gave, or the run's error; empty where none was given.
  final String why;

  /// When it ended, as the machine wrote it.
  final String at;
}

/// How a task's agent ended, as its adapter read its last event.
class AgentEnded {
  /// Constructor taking every field.
  const AgentEnded({
    required this.at,
    required this.finished,
    this.error = '',
    this.source = '',
    this.status,
    this.unpushed = 0,
    this.lastAnswer = '',
    this.result,
  });

  /// Reads one from a reply.
  factory AgentEnded.from(Map<String, dynamic> map) => AgentEnded(
    at: wireString(map, 'at'),
    finished: map['finished'] == true,
    error: wireString(map, 'error'),
    source: wireString(map, 'source'),
    status: map['status'] is int ? map['status'] as int : null,
    unpushed: wireInt(map, 'unpushed'),
    lastAnswer: wireString(map, 'answer'),
    result: map['result'] is Map<String, dynamic> ? TaskResult.from(map['result'] as Map<String, dynamic>) : null,
  );

  /// When the log's last line was written.
  final String at;

  /// Whether the agent answered its prompt to the end; false where the run stopped before that.
  final bool finished;

  /// What went wrong, as the agent or the provider gave it; empty where it finished.
  final String error;

  /// Whose the error is: `provider` or `agent`.
  final String source;

  /// The provider's HTTP status, where the provider refused.
  final int? status;

  /// How many changed files never reached the gate.
  final int unpushed;

  /// The agent's last answer at the end of the run, as Tasks1's `answer` gives it; empty where none was written.
  final String lastAnswer;

  /// The result file the task was asked to hand back and how it stood at the end; null where none was asked.
  final TaskResult? result;

  /// Whether a person has to look: it stopped before its end, or left work that never reached the
  /// gate.
  bool get needsSomebody => !finished || unpushed > 0;

  /// Whose refusal it was, named so the person knows where to look: the provider's account, its
  /// key or its limits, or the agent itself.
  String get whose {
    if (source != 'provider') return 'The agent ended with an error';
    return switch (status) {
      402 => 'The provider refused it: no credits left (402)',
      401 => 'The provider refused its key (401)',
      403 => 'The provider refused it (403): the key may not do this, or a limit was reached',
      429 => 'The provider refused it: too many requests, or a limit reached (429)',
      null => 'The provider refused it',
      final other => 'The provider refused it ($other)',
    };
  }

  /// In words, for a tile and for *Needs you*.
  String get words {
    final files = unpushed == 1
        ? '1 changed file never reached the gate'
        : '$unpushed changed files never reached the gate';
    if (finished) return unpushed > 0 ? 'The agent finished, but $files.' : 'The agent finished.';
    final said = error.trim().isEmpty ? '' : ': ${error.trim()}';
    return '$whose$said${unpushed > 0 ? '. $files' : ''}';
  }
}

/// What bringing a task up to its source did (`RefreshTask`).
class TaskRefreshed {
  /// `MOVED`, `UNCHANGED`, `NOT_GATED` or `FAILED`; another is said as it comes.
  final String outcome;

  /// Each branch that moved, and the commit it names now.
  final Map<String, String> moved;

  /// Why, for `FAILED`.
  final String detail;

  /// Whether its agent heard of it.
  final bool told;

  /// Constructor taking every field.
  const TaskRefreshed({
    required this.outcome,
    this.moved = const <String, String>{},
    this.detail = '',
    this.told = false,
  });

  /// Reads one from a reply.
  factory TaskRefreshed.from(Map<String, dynamic> map) => TaskRefreshed(
    outcome: wireString(map, 'outcome'),
    moved: <String, String>{
      for (final each in (map['moved'] is Map ? map['moved'] as Map : const <String, dynamic>{}).entries)
        '${each.key}': '${each.value}',
    },
    detail: wireString(map, 'detail'),
    told: map['told'] == true,
  );

  /// What it did, for [task], in one line.
  String wordsFor(String task) {
    String short(String commit) => commit.length > 12 ? commit.substring(0, 12) : commit;
    return switch (outcome) {
      'MOVED' =>
        '${[for (final each in moved.entries) '${each.key} moved to ${short(each.value)}'].join(', ')}; '
            '${told ? 'its agent was told, and git fetch porelo brings it' : 'its agent was not told - git fetch porelo in $task brings it'}',
      'UNCHANGED' => '$task is up to date with its source.',
      // Only a task with no gate at all answers this: one started without a gate, or an offline one.
      // An online task has a gate too, and answers MOVED or UNCHANGED.
      'NOT_GATED' =>
        '$task has no gate, so there is nothing here to bring up to its source: '
            'it was started without one, or it is offline.',
      'FAILED' => '$task could not be brought up to its source: $detail',
      _ => '$task: ${outcome.toLowerCase().replaceAll('_', ' ')}${detail.isEmpty ? '' : ': $detail'}',
    };
  }
}

/// What a task holds that never reached the gate.
///
/// **Asked for one task, never on a listing.** Every other field about a task comes from one `ps`
/// and the state directory; this one runs git inside the container, which on a list a client
/// redraws would be a call per row — the cost `since` and `behindMeasured` both exist to avoid.
class HeldWork {
  /// Whether what it holds could be established at all.
  ///
  /// **Not *"holds nothing"*.** Holding nothing is readable with two zeros. Unreadable means
  /// nobody could look: a task killed, or stopped by a Porelo that left no note. Absence rendering
  /// as nothing-to-worry-about is the failure this separation exists to prevent — the same one
  /// that put `readable` on `Credentials` and `Providers`.
  final bool readable;

  /// Files changed and not committed.
  final int changedFiles;

  /// Commits on no remote.
  final int unpushedCommits;

  /// When this was true, or null while the task runs and the answer is current.
  ///
  /// For a stopped task the workspace lives inside a container that is no longer up, so the only
  /// source is what the stop wrote down — and *"holds"* and *"held"* are two different sentences.
  final DateTime? asOf;

  /// Constructor taking every field.
  const HeldWork({required this.readable, required this.changedFiles, required this.unpushedCommits, this.asOf});

  /// Reads one from a reply.
  factory HeldWork.from(Map<String, dynamic> map) {
    final at = map['asOf'];
    return HeldWork(
      readable: map['readable'] == true,
      changedFiles: wireInt(map, 'changedFiles'),
      unpushedCommits: wireInt(map, 'unpushedCommits'),
      asOf: at is String && at.isNotEmpty ? DateTime.tryParse(at) : null,
    );
  }

  /// Whether it holds anything at all. **Meaningless unless [readable].**
  bool get holdsSomething => readable && (changedFiles > 0 || unpushedCommits > 0);

  /// Whether the answer is what is true now rather than what was true when it stopped.
  bool get current => asOf == null;
}

/// One thing a first start found in a checkout, and the file it was read from.
class Finding {
  /// What kind of thing it is: a package, a tool, another setting.
  final String what;

  /// What it is; beginning `unknown: `, it could not be read without running something, and says why.
  final String value;

  /// The file it was read from.
  final String source;

  /// What the plugin says of it, such as why a lookup could not confirm it; empty where it says nothing.
  final String note;

  /// Constructor taking every field.
  const Finding({this.what = '', this.value = '', this.source = '', this.note = ''});

  /// Reads one from a reply.
  factory Finding.from(Map<String, dynamic> map) => Finding(
    what: map['what'] as String? ?? '',
    value: map['value'] as String? ?? '',
    source: map['source'] as String? ?? '',
    note: map['note'] as String? ?? '',
  );
}

/// One thing a task's image was built with, and where that came from.
class ImageSetting {
  /// What it is; a value may hold `<withheld>` where the machine does not repeat it.
  final String value;

  /// Where it came from: `project.yml`, `porelo`, `agent package`, or the words a start prints for a
  /// repository's own image; one this client does not know is shown as it comes.
  final String source;

  /// Constructor taking both.
  const ImageSetting({this.value = '', this.source = ''});

  /// Reads one from a reply; nothing there is an empty one.
  factory ImageSetting.from(Object? map) => map is Map
      ? ImageSetting(value: map['value'] as String? ?? '', source: map['source'] as String? ?? '')
      : const ImageSetting();

  static List<ImageSetting> _list(Object? list) =>
      list is List ? <ImageSetting>[for (final each in list) ImageSetting.from(each)] : const <ImageSetting>[];
}

/// What a task's image was built with, as the image itself recorded it.
///
/// **Asked for one task, when somebody opens it**, and read from the image's label: an older image, or a
/// label that cannot be read, answers [known] false with every value empty, which says nothing about
/// what is in it.
class ImageSettings {
  /// Whether the image says at all. Everything below is empty when it does not.
  final bool known;

  /// The image it was built on.
  final ImageSetting baseImage;

  /// Packages, read from install commands only, so a snippet may install more than this names.
  final List<ImageSetting> packages;

  /// Tools.
  final List<ImageSetting> tools;

  /// The snippet's lines, verbatim.
  final List<ImageSetting> lines;

  /// The agent.
  final ImageSetting agent;

  /// The agent's version; empty unless shaped like a version.
  final String agentVersion;

  /// The security class.
  final ImageSetting securityClass;

  /// When the image was built, as the machine wrote it.
  final String recorded;

  /// What the repository took away from its project's settings; empty from a Porelo older than the field.
  final List<RemovedSetting> removed;

  /// Constructor taking every field.
  const ImageSettings({
    required this.known,
    this.baseImage = const ImageSetting(),
    this.packages = const <ImageSetting>[],
    this.tools = const <ImageSetting>[],
    this.lines = const <ImageSetting>[],
    this.agent = const ImageSetting(),
    this.agentVersion = '',
    this.securityClass = const ImageSetting(),
    this.recorded = '',
    this.removed = const <RemovedSetting>[],
  });

  /// Reads one from a reply.
  factory ImageSettings.from(Map<String, dynamic> map) => ImageSettings(
    known: map['known'] == true,
    baseImage: ImageSetting.from(map['baseImage']),
    packages: ImageSetting._list(map['packages']),
    tools: ImageSetting._list(map['tools']),
    lines: ImageSetting._list(map['lines']),
    agent: ImageSetting.from(map['agent']),
    agentVersion: map['agentVersion'] as String? ?? '',
    securityClass: ImageSetting.from(map['securityClass']),
    recorded: map['recorded'] as String? ?? '',
    removed: RemovedSetting.list(map['removed']),
  );
}

/// What setting or clearing a caption did.
class Labelled {
  /// `LABELLED`, `CLEARED`, `NOT_A_TASK`, `NOT_RECORDED` or `FAILED`.
  ///
  /// A string rather than an enum, by the rule that already covers [Outcome]: a value added later
  /// must render rather than throw.
  final String outcome;

  /// The caption as it now stands. Empty when it was cleared.
  final String label;

  /// Constructor taking both.
  const Labelled({required this.outcome, required this.label});

  /// Reads one from a reply.
  factory Labelled.from(Map<String, dynamic> map) =>
      Labelled(outcome: wireString(map, 'outcome'), label: wireString(map, 'label'));

  /// Whether anything changed.
  bool get worked => outcome == 'LABELLED' || outcome == 'CLEARED';

  /// Words for a person.
  String get words => switch (outcome) {
    'LABELLED' => 'It reads as "$label" now. Its real name has not moved.',
    'CLEARED' => 'The caption is gone. It reads as its own name again.',
    'NOT_A_TASK' => 'There is no work by that name here.',
    // Started by an older Porelo, which recorded nothing to write a caption into. A state, not
    // a failure of this action.
    'NOT_RECORDED' => 'This was started by an older Porelo, which kept nowhere to write a caption.',
    'FAILED' => 'That did not work.',
    _ => outcome.toLowerCase().replaceAll('_', ' '),
  };
}

/// One piece of work an emergency stop reached.
class PanickedTask {
  /// The container name of the work that was stopped.
  ///
  /// **Not what `Start` takes**: bringing the work back is `Start` with its project and the name
  /// within the project, [Task.task], which is carried on the listed task and never cut from this.
  final String name;

  /// How many helper processes it had.
  final int helpers;

  /// Its helpers that outlived the stop. Empty is the normal case.
  final List<String> surviving;

  /// Constructor taking every field.
  const PanickedTask({required this.name, required this.helpers, required this.surviving});

  /// Reads one from a reply.
  factory PanickedTask.from(Map<String, dynamic> map) => PanickedTask(
    name: wireString(map, 'name'),
    helpers: wireInt(map, 'helpers'),
    surviving: wireStrings(map, 'surviving'),
  );
}

/// What an emergency stop did.
///
/// **It stops and never removes.** Every workspace, every log and every commit that never reached
/// the gate is exactly where it was, and `Start` brings a task back with the work it had. An
/// interface that presented this as a cleanup would send somebody looking for work that is still
/// there — which is why what this carries is *what survived*, not what was cleared away.
class Panicked {
  /// The work it reached.
  ///
  /// **Every task that was *running* when the call arrived, and no other.** A task that was
  /// already stopped is absent rather than listed — so *"stopped the 3 that were running"* is
  /// honest and *"stopped 3 of 7"* is not: this call never saw the other four, and somebody who
  /// reads *"of 7"* goes looking for what happened to them.
  final List<PanickedTask> tasks;

  /// Every helper that outlived its stop, across all of them, **by name**.
  ///
  /// A flattening of the per-task lists rather than a second source: nothing can appear here whose
  /// task is not in [tasks]. Named rather than counted because a person has to kill these by hand,
  /// and a number is not something anybody can act on.
  final List<String> surviving;

  /// Whether this was a preview and nothing was actually stopped.
  ///
  /// **Then every `surviving` is empty because nothing was attempted**, not because nothing would
  /// survive. Rendering a dry run's empty list as *"everything will stop cleanly"* would be a
  /// promise made out of an absence of evidence.
  final bool previewed;

  /// The emergency stop's hold that stands after the stop, keeping back every start that runs with nobody attending;
  /// on a preview the one that already stands. Null where none stands or it could not be written.
  final StartsHold? hold;

  /// Why the hold could not be written, in the machine's words; null where it was written (on a preview: would be).
  final String? holdFailed;

  /// Whether the machine said which helpers outlived the stop: an answer without the list is not one where none did.
  final bool survivingSaid;

  /// How many pieces of work it reached.
  int get stopped => tasks.length;

  /// Every helper that outlived its stop, as [surviving] and each task's own list name it, each once.
  ///
  /// Both are read, since the window cannot see that the machine's whole list holds every task's.
  List<String> get allSurviving => <String>{...surviving, for (final task in tasks) ...task.surviving}.toList();

  /// Constructor taking every field.
  const Panicked({
    required this.tasks,
    required this.surviving,
    required this.previewed,
    this.hold,
    this.holdFailed,
    this.survivingSaid = true,
  });

  /// Reads one from a reply.
  factory Panicked.from(Map<String, dynamic> map) {
    final hold = map['hold'] == null ? null : StartsHold.from(map['hold']);
    final failed = map['holdFailed'];
    return Panicked(
      tasks: wireList(map, 'tasks').map(PanickedTask.from).toList(),
      surviving: wireStrings(map, 'surviving'),
      survivingSaid: map['surviving'] is List,
      previewed: map['previewed'] == true,
      // Only an emergency stop's hold is this stop's: another kind here is the machine's mistake, never shown as it.
      hold: hold != null && hold.isEmergency ? hold : null,
      holdFailed: failed is String && failed.trim().isNotEmpty ? failed.trim() : null,
    );
  }
}

/// What a stop did. A stop keeps the task: its container is its workspace.
class Stopped {
  /// What became of it.
  final Outcome outcome;

  /// How many helpers were stopped.
  final int helpers;

  /// How many helpers outlived the stop and have to be killed by hand, or null if not reported.
  final int? surviving;

  /// The surviving helpers' names, when the daemon supplies a list rather than a count.
  final List<String> survivors;

  /// What the machine adds in its own words, or empty.
  final String detail;

  /// Constructor taking every field.
  const Stopped({
    required this.outcome,
    required this.helpers,
    required this.surviving,
    this.survivors = const <String>[],
    this.detail = '',
  });

  /// Reads one from a reply.
  factory Stopped.from(Map<String, dynamic> map) {
    final value = map['surviving'];
    final names = value is List && value.every((name) => name is String) ? value.cast<String>() : null;
    return Stopped(
      outcome: Outcome(wireString(map, 'outcome')),
      helpers: wireInt(map, 'helpers'),
      surviving: value is num ? value.toInt() : names?.length,
      survivors: names ?? const <String>[],
      detail: wireString(map, 'detail'),
    );
  }
}

/// What a removal did, or refused to do.
class Removed {
  /// What became of it.
  final Outcome outcome;

  /// What the task holds, when that is why it was refused.
  final String work;

  /// Where rescued work was put, when it was rescued.
  final String rescuedRef;

  /// Whether the container was removed.
  final bool removed;

  /// How many paths the container held that its image did not, gone with it: `Remove`'s
  /// `discarded` is a count of paths, not bytes. Null where the machine removed it and could not count them.
  final int? discarded;

  /// What the machine adds in its own words, or empty: a refusal's or a failure's reason.
  final String detail;

  /// Constructor taking every field.
  const Removed({
    required this.outcome,
    required this.work,
    required this.rescuedRef,
    required this.removed,
    required this.discarded,
    this.detail = '',
  });

  /// Reads one from a reply.
  factory Removed.from(Map<String, dynamic> map) => Removed(
    outcome: Outcome(wireString(map, 'outcome')),
    work: wireString(map, 'work'),
    rescuedRef: wireString(map, 'rescuedRef'),
    removed: map['removed'] == true,
    discarded: switch (map['discarded']) {
      final num count => count.toInt(),
      _ => null,
    },
    detail: wireString(map, 'detail'),
  );
}
