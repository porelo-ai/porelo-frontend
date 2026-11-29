import 'dart:async';

import 'package:porelo_planning/porelo_planning.dart';

import 'fleet_backend.dart';
import 'machines.dart';
import 'operations.dart';
import 'settings.dart';
import 'start_refusals.dart';
import 'task_names.dart' show taskNameProblem;
import 'window_log.dart';
import '../client/models.dart' show AgentEnded, Mode, StartEvent, StartParts, Task;
import '../client/porelo_client.dart' show StartProgress;
import '../wire/varlink_exception.dart';

/// The selected machine while it is watched, else null: one not opened yet cannot take work.
Machine? _watchedCurrent(Machines machines) =>
    machines.all.isEmpty || machines.watching(machines.current) == null ? null : machines.current;

/// The machine a task the planner orders for a project runs on: one of [watched] that carries the project, its host
/// where a host carries it, otherwise [current], the machine the window is connected to.
Machine? plannedTaskMachine(Iterable<Machine> watched, Machine? current, bool Function(Machine) carries) {
  final carrying = [
    if (current != null && carries(current)) current,
    ...watched.where((machine) => machine != current && carries(machine)),
  ];
  return carrying.where((machine) => machine.kind == 'host').firstOrNull ?? carrying.firstOrNull ?? current;
}

/// The agent and model a person chose for a discussion of an idea, or null where they turned it away.
typedef DiscussionChoice = ({String agent, String model});

/// Asks the person on [machine] which agent and model discuss [task]'s idea for [project].
typedef ChooseDiscussion = Future<DiscussionChoice?> Function(Machine machine, String project, PlanningTaskOrder task);

/// Starts each task the planner orders with Porelo's Start, on the machine that carries its project, and keeps its
/// offer beside the machine and the container Start made.
class WindowTaskStarts {
  /// Takes where a project's tasks run, how that machine is asked, and where an offer is kept.
  WindowTaskStarts({
    required this.machineFor,
    required this.backendOf,
    required this.settings,
    required this.providerOf,
    this.machineNamed = _noMachine,
  });

  /// The watched machines' own: a project's tasks run where [plannedTaskMachine] says.
  factory WindowTaskStarts.of(Machines machines, PlanningClient client) => WindowTaskStarts(
    machineFor: (project) => plannedTaskMachine(
      machines.all,
      _watchedCurrent(machines),
      (machine) => machines.watching(machine)?.listedProjects.any((each) => each.name == project) ?? false,
    ),
    backendOf: (machine) => machines.watching(machine)?.backend,
    settings: machines.settings,
    providerOf: (source) => client.providers.where((provider) => identical(provider.source, source)).firstOrNull?.name,
    machineNamed: (name) => machines.all.where((machine) => machine.name == name).firstOrNull,
  );

  /// The machine a project's tasks run on, or null where none is watched.
  final Machine? Function(String project) machineFor;

  /// How that machine is asked.
  final FleetBackend? Function(Machine) backendOf;

  /// Where an offer is kept.
  final Settings settings;

  /// The name of the provider of planning whose source this is, or null where none is.
  final String? Function(PlanningSource source) providerOf;

  /// The watched machine by that name, or null where none is.
  final Machine? Function(String name) machineNamed;

  /// Told each start confirmed with its task's name.
  void Function(PlannedOffer kept)? onConfirmed;

  /// Asks the person for a discussion's agent and model; where none asks, the order's own are taken.
  ChooseDiscussion? chooseDiscussion;

  /// Told the task a discussion started, as the machine lists it, so the person is shown its session.
  void Function(Machine machine, Task task)? onDiscussionStarted;

  /// Told the machine and the agent a start was refused for, with what to call it, so its sign-in is offered there;
  /// answers whether *Needs you* offers it now.
  bool Function(Machine machine, FleetBackend on, String agent, String label)? onSignInNeeded;

  /// Where a start's progress runs as one of the window's operations; none where nothing shows it.
  Operations? operations;

  /// Opens an operation, by its id, for a start the person pressed.
  void Function(String id)? openOperation;

  static Machine? _noMachine(String name) => null;

  final _startedOn = <(String, String), Machine>{};

  /// The machine a task this window started for [project] runs on, by the container Start made; after a restart, the
  /// watched machine its kept offer names.
  Machine? startedOn(String project, String container) =>
      _startedOn[(project, container)] ??
      switch (settings.plannedOffers.where((kept) => kept.container == container && kept.project == project).toList()) {
        [final kept] => machineNamed(kept.machine),
        _ => null,
      };

  /// Starts [task] of [story] for [project] with exactly what the order gives, as the planning screen's start hook.
  ///
  /// A discussion of an idea is the person's: they choose its agent and model through [chooseDiscussion], and it starts
  /// over every repository of the project, read only, as no story's task.
  ///
  /// A refusal, by the machine or for want of one, is a [PlanningRefusal] in the machine's words.
  ///
  /// What Start says on the way runs as one of the window's [operations], listed only: a start the planner ordered after
  /// a report was pressed by nobody.
  Future<PlanningTaskStarted> call(PlanningSource source, String project, String story, PlanningTaskOrder task) =>
      _keptWhileStarting(source, project, story, task, pressed: false);

  /// Starts [task] as [call] does, for a press on the planning screen: its operation opens as soon as Start says the
  /// first thing, as a start from the start form does, so the person sees how far it is.
  ///
  /// The screen's run calls it having reserved the offer, so that run is told the task's reports.
  Future<PlanningTaskStarted> pressed(
    PlanningSource source,
    String project,
    String story,
    PlanningTaskOrder task,
  ) async {
    final offer = task.offer;
    final returned = Completer<void>();
    if (offer != null) _fromTheScreen[offer] = (source, returned.future);
    try {
      return await _keptWhileStarting(source, project, story, task, pressed: true);
    } on Object {
      // A Start Porelo refused is reported through the run that holds its failure; nothing else of it is.
      if (offer != null && !settings.refusedStarts.any((each) => each.offer == offer)) _fromTheScreen.remove(offer);
      rethrow;
    } finally {
      // The run keeps what Start answered only once this returned, after the microtasks it waits through.
      Timer.run(returned.complete);
    }
  }

  final _fromTheScreen = <String, (PlanningSource, Future<void>)>{};

  /// The source of the screen's run that handed [offer] to Start in this window's life, once that run holds what
  /// Start answered; null where the window asked Start itself, or before this window started.
  Future<PlanningSource?> screenRunOf(String offer) async {
    final (source, returned) = _fromTheScreen[offer] ?? (null, null);
    if (returned == null) return null;
    await returned;
    return source;
  }

  /// Forgets that the screen's run handed [offer] on, where its reports go past that run.
  void notFromTheScreen(String offer) => _fromTheScreen.remove(offer);

  Future<PlanningTaskStarted> _keptWhileStarting(
    PlanningSource source,
    String project,
    String story,
    PlanningTaskOrder task, {
    required bool pressed,
  }) async {
    final offer = task.offer;
    if (offer != null) _starting.add(offer);
    try {
      return await _start(source, project, story, task, pressed: pressed);
    } finally {
      if (offer != null) {
        _starting.remove(offer);
        _ownNames.remove(offer);
      }
    }
  }

  final _starting = <String>[];

  /// How many names a reviewer of one repository is tried under before its start is refused.
  static const mostReviewerNames = 9;

  /// The names of their own a start of this window holds until it ends, by its offer: a second such start of the same
  /// repository reads the machine's tasks before the first one's stands.
  final _ownNames = <String, (String, String, String)>{};

  /// The task name a [reviewer] of [repository], or an author building an issue its run held back, starts under: never
  /// the repository's own task, which the push's reviewer may not take and whose running author would take the build
  /// over, never one a task of [project] holds, stopped or not, since Start would take that one up again with its older
  /// head and points, and never one Porelo would refuse as a name. Refused before any offer is handed where the
  /// machine's tasks cannot be read or no name is left.
  Future<String> _ownName(
    FleetBackend backend,
    Machine machine,
    String project,
    String repository,
    String? offer, {
    required bool reviewer,
  }) async {
    final who = reviewer ? 'the reviewer' : 'the build';
    final List<Task> listed;
    try {
      listed = await backend.tasks();
    } on Exception catch (error) {
      final words = 'The tasks on ${machine.name} could not be read to name $who of $repository: $error';
      throw PlanningRefusal('StartRefused', {'detail': words}, words);
    }
    final taken = {
      for (final each in listed)
        if (each.project == project) each.task,
      for (final (onMachine, ofProject, name) in _ownNames.values)
        if (onMachine == machine.name && ofProject == project) name,
    };
    String? problem;
    final first = reviewer ? '$repository-reviewer' : '$repository-2';
    final last = reviewer ? '$repository-reviewer-$mostReviewerNames' : '$repository-$mostReviewerNames';
    for (var n = reviewer ? 1 : 2; n <= mostReviewerNames; n++) {
      final name = reviewer ? (n == 1 ? first : '$repository-reviewer-$n') : '$repository-$n';
      if (taken.contains(name)) continue;
      problem = taskNameProblem(name, project: project);
      if (problem != null) continue;
      if (offer != null) _ownNames[offer] = (machine.name, project, name);
      return name;
    }
    final words = problem != null
        ? 'No task name for $who of $repository in $project is one Porelo takes: $problem'
        : reviewer
        ? 'Every reviewer name of $repository in $project on ${machine.name} is held by a task, up to '
              '$last; remove a reviewer that is done, then start this one again.'
        : 'Every name from $first to $last in $project on ${machine.name} is held by a task; remove one that is done, '
              'then start this one again.';
    throw PlanningRefusal(reviewer ? 'NoReviewerName' : 'NoTaskName', {'detail': words}, words);
  }

  /// Whether a start of [offer] runs in this window: its task is kept by that start, never by a sweep.
  bool isStarting(String offer) => _starting.contains(offer);

  Future<PlanningTaskStarted> _start(
    PlanningSource source,
    String project,
    String story,
    PlanningTaskOrder task, {
    required bool pressed,
  }) async {
    final machine = machineFor(project);
    if (machine == null) {
      const words = 'No watched machine to start the task on. Watch the machine that carries the project.';
      throw PlanningRefusal('NoMachine', {'detail': words}, words);
    }
    final backend = backendOf(machine);
    if (backend == null) {
      final words = '${machine.name} is not answering yet: it is being opened. Start the task once it answers.';
      throw PlanningRefusal('NotWatchedYet', {'detail': words}, words);
    }
    final discussion = task.discussion;
    final shown = _StartShown(
      () => operations,
      title: discussion ? 'Discuss an idea in $project' : 'Start ${_named(task, story)}',
      machine: machine.name,
      open: pressed ? openOperation : null,
    );
    // Before the offer is handed and before anything is asked of the machine: an order the window cannot start as
    // it stands starts nothing.
    final parts = _partsOf(task);
    final Future<StartProgress> Function() start;
    switch ((discussion, task.repository, task.result)) {
      case (true, _, _):
        // Asked before the offer is handed and before the person chooses: a machine that cannot is said at once.
        final String? why;
        try {
          why = await Future.sync(backend.whyNoDiscussion);
        } on Exception catch (error) {
          final words = 'Whether ${machine.name} can start a discussion could not be read: $error';
          throw PlanningRefusal('StartRefused', {'detail': words}, words);
        }
        if (why != null) throw PlanningRefusal('NoDiscussion', {'detail': why}, why);
        final chosen = await (chooseDiscussion ?? _asOrdered)(machine, project, task);
        if (chosen == null) {
          const words = 'The discussion was not started.';
          throw const PlanningRefusal('NotStarted', {'detail': words}, words);
        }
        // The person chose for the machine the form named; one no longer watched, or no longer the project's, is
        // never started on in its place.
        if (!identical(machineFor(project), machine)) {
          final words = '${machine.name} no longer carries $project for this window; the discussion was not started.';
          throw PlanningRefusal('NoMachine', {'detail': words}, words);
        }
        start = () => backend.startDiscussion(
          project: project,
          agent: chosen.agent,
          model: chosen.model,
          mode: Mode(task.mode),
          prompt: task.prompt,
          parts: parts,
          callerKey: task.offer,
          onEvent: shown.add,
        );
      case (false, final repository?, final result):
        // Which task Start is asked for is the order's to say, never read from a role: one it marks to run beside
        // the repository's own task gets a free name here, since only the window reads the machine's tasks; an
        // author sent back runs the task the order names again; any other is the repository's own. The role's
        // workspace only shapes a name of the window's own.
        final named = task.ownTask
            ? await _ownName(
                backend,
                machine,
                project,
                repository,
                task.offer,
                reviewer: task.role?.workspace == 'foreign',
              )
            : task.task;
        start = () => backend.startOrdered(
          task: named,
          project: project,
          repository: repository,
          agent: task.agent,
          model: task.model,
          mode: Mode(task.mode),
          prompt: task.prompt,
          parts: parts,
          callerKey: task.offer,
          onEvent: shown.add,
          result: result,
          // The issues as the planner holds them now, each a name and a text; Start mounts them read only.
          given: {for (final file in task.given) file.name: file.text},
          // The tracker issue and phase a task of a project kept in a tracker works; absent for one kept in Markdown.
          work: switch (task.work) {
            final work? => (issue: work.issue, phase: work.phase),
            null => null,
          },
        );
      default:
        final words = 'The planner ordered ${_named(task, story)}, which this window cannot start.';
        throw PlanningRefusal('UnknownOrder', {'detail': words}, words);
    }
    // Handed before Start is asked: whatever Start answers, this offer is not started again, unless a later window finds
    // that Start never made its task.
    if (task.offer case final offer?) {
      if (settings.planningOfferHanded(offer)) {
        const words = 'This offer has already been handed to Start.';
        throw const PlanningRefusal('OfferConsumed', {'detail': words}, words);
      }
      // Kept until its task is: a window that ends before Start answers finds the task again by the offer.
      await settings.handPlanningOffer(
        offer,
        // Nothing is kept of a discussion, so nothing of one waits to be found again.
        pending: switch (providerOf(source)) {
          _ when discussion => null,
          final provider? => PendingStart(
            offer: offer,
            machine: machine.name,
            provider: provider,
            project: project,
            story: story,
            discussion: discussion,
            result: discussion ? null : task.result,
            role: task.role?.name,
            endKind: task.role?.endKind.wire,
            issues: discussion ? const [] : task.issues,
          ),
          null => null,
        },
      );
    }
    final StartProgress answer;
    try {
      try {
        answer = await start();
      } on Exception catch (error) {
        await _refused(task.offer);
        final said = startRefusalSaid(error);
        final refused = said is SignInNeeded ? said.labelled(await _labelOf(backend, said.agent)) : said;
        // One set of words for every start path, never the wire's type name alone.
        final words = startRefusalWords(refused, machine: machine.name);
        // Said only where the offer answered that its row stands.
        final offered =
            refused is SignInNeeded && (onSignInNeeded?.call(machine, backend, refused.agent, refused.label) ?? false);
        final told = offered ? '$words Needs you offers its sign-in.' : words;
        if (poreloStartRefusal(error) case (final name, final parameters)) {
          await _keepRefused(source, project, story, task, machine, name, parameters, words);
        }
        _sayRefused(machine, project, story, task, words);
        shown.refused(refused);
        // The board reads a refusal's detail first: it carries these words, which say the machine's own within them.
        throw switch (error) {
          VarlinkException() => PlanningRefusal(
            error.simpleName,
            {...error.parameters, 'detail': told},
            told,
            error.isMethodNotFound,
          ),
          SignInNeeded(:final agent, :final running) => PlanningRefusal('SignInNeeded', {
            'agent': agent,
            'running': ?running,
            'detail': told,
          }, told),
          // The window's refusals of a start, each already in words.
          _ => PlanningRefusal('StartRefused', {'detail': told}, told),
        };
      }
    } on Object catch (error) {
      // Whatever ended the start, an error of the window's own among them, its operation ends with it, as failed:
      // never one left running for ever. One already ended is not ended again.
      shown.refused(error);
      rethrow;
    }
    final container = answer.container ?? '';
    if (container.isEmpty || !_started(answer)) {
      await _refused(task.offer);
      final printed = reasonFirst(answer.output);
      final words = printed.isNotEmpty
          ? printed
          : '${machine.name} answered Start with ${answer.action?.name ?? 'no action'} and exit code '
                '${answer.exitCode ?? 'none'}, starting no task.';
      _sayRefused(machine, project, story, task, words);
      shown.refused(_Said(words));
      throw PlanningRefusal('StartRefused', {'detail': words}, words);
    }
    // Its agent runs: the operation has done its part, and the task's own session takes over.
    shown.done();
    _startedOn[(project, container)] = machine;
    // Start answers the container alone; the task's name within the project is what the machine lists for it.
    final listed = (await backend.tasks()).where((each) => each.name == container).firstOrNull;
    final name = listed?.task ?? '';
    if (name.isEmpty) {
      final words = '${machine.name} started $container but does not list its task name.';
      throw PlanningRefusal('NotListed', {'detail': words}, words);
    }
    if ((discussion, listed) case (true, final started?)) {
      // Its idea comes back as a report its planner reads itself: nothing more is kept of it.
      if (task.offer case final offer?) await settings.forgetPendingStart(offer);
      onDiscussionStarted?.call(machine, started);
    }
    // A discussion is no story's task: its end is the person's, not a run's to report.
    if ((task.offer, providerOf(source)) case (final offer?, final provider?) when !discussion) {
      // An end the task showed as it started is an earlier run's, never this one's.
      await settings.rememberPlanningOffer(
        machine: machine.name,
        container: container,
        offer: offer,
        provider: provider,
        project: project,
        story: story,
        task: name,
        ended: switch (listed?.agentEnded) {
          final ended? => plannedEndKey(ended),
          null => null,
        },
        run: listed?.run,
        // A planned stage hands its result file in before its end is reported.
        result: task.result,
        // What the task works on, for its tile and row.
        role: task.role?.name,
        endKind: task.role?.endKind.wire,
        issues: task.issues,
      );
      if (settings.plannedOffer(machine.name, container) case final kept?) onConfirmed?.call(kept);
    }
    return PlanningTaskStarted(task: name, container: container);
  }

  /// Writes a refused Start of [task] to the window's log, alike on every way Start refuses. The person reads it once,
  /// where it was asked for: a start pressed on the board in the board's line, a start the planner ordered after a
  /// report where the window says a refused report.
  void _sayRefused(Machine machine, String project, String story, PlanningTaskOrder task, String words) {
    final said = 'Start of ${_named(task, story)} for $project on ${machine.name} was refused: $words';
    windowLog.warn('Planning: $said', machine: machine.name);
  }

  /// The parts [task]'s order names, as they are: its rights always, an order naming none as an empty list, so the
  /// machine's default set never applies to a planned start. An order that reaches here was read by the planning
  /// screen, which takes none without its rights, its services and the tasks it reads, none with a right, a
  /// place or an account that is no such thing, none whose workspace is not its role's, none at another task's
  /// work without a task name of its own, and no role whose name holds a control or a direction character.
  ///
  /// One order is refused here, before anything is handed or asked: a discussion that would write. The person is
  /// told it reads every repository and pushes nothing, so one ordered otherwise is not started under those words.
  static StartParts _partsOf(PlanningTaskOrder task) {
    if (task.discussion &&
        (!task.allRepositories || task.noGate || task.place != null || task.rights.contains('push'))) {
      const words =
          'The planner ordered a discussion that does not read every repository read only without the right to '
          'push, so nothing was started.';
      throw const PlanningRefusal('UnknownOrder', {'detail': words}, words);
    }
    return StartParts(
      rights: task.rights,
      projectServices: task.projectServices,
      readOnly: task.readOnly,
      allRepositories: task.allRepositories,
      noGate: task.noGate,
      place: task.place?.toJson(),
      readLanded: task.readLanded,
      writeAs: task.writeAs,
    );
  }

  /// What an order's task is called where the window speaks of it: its role by the name its project gave it, as it
  /// is, never a word of the window's own.
  static String _named(PlanningTaskOrder task, String story) => task.discussion
      ? 'a discussion'
      : 'the task of the role ${task.role?.name ?? 'not named'} of $story'
            '${task.repository == null ? '' : ' in ${task.repository}'}';

  /// The refusals of Start the planner names, whose parameters it is handed; any other goes by its name and words.
  static const plannerNamedRefusals = {
    'UnknownForge',
    'NoPullRequest',
    'NotTheTasksPush',
    'StartRuleBroken',
    'RightsChanged',
    'PlaceUnreadable',
    'AdapterNotInstalled',
  };

  /// Told each refusal Porelo answered to a start of story work this window handed an offer to Start for, once it is
  /// kept to be reported to the offer's planner.
  void Function(RefusedStart refused)? onRefused;

  /// Keeps that Porelo refused [task]'s start, to be reported to its planner: only story work whose offer was handed to
  /// Start, never a discussion, which is no story's task. Not kept is said in the log; the start's refusal stands.
  Future<void> _keepRefused(
    PlanningSource source,
    String project,
    String story,
    PlanningTaskOrder task,
    Machine machine,
    String name,
    Map<String, Object?> parameters,
    String words,
  ) async {
    final (offer, provider) = (task.offer, providerOf(source));
    if (offer == null || provider == null || task.discussion) return;
    try {
      final refused = RefusedStart.bounded(
        offer: offer,
        machine: machine.name,
        provider: provider,
        project: project,
        story: story,
        // The run's own name where it pushes at a gate, else its offer, as the planner keys a run that made no task.
        task: task.task ?? task.place?.gatePush ?? offer,
        name: name,
        // Only a refusal the planner names carries its values on: any other may hold what the window never shows.
        parameters: plannerNamedRefusals.contains(name) ? parameters : const {},
        detail: words,
      );
      await settings.keepRefusedStart(refused);
    } on Object catch (error) {
      windowLog.warn(
        'Planning: the refused start of $offer could not be kept to report: $error',
        machine: machine.name,
      );
    }
    // Told also where it could not be written: it is still reported in this window's life.
    if (settings.refusedStarts.where((each) => each.offer == offer).firstOrNull case final kept?) onRefused?.call(kept);
  }

  /// No task stands for [offer]: nothing is left to find again.
  Future<void> _refused(String? offer) async {
    if (offer != null) await settings.forgetPendingStart(offer);
  }

  /// What the machine's `Agents` answer calls [agent], or empty where it does not answer or label it.
  static Future<String> _labelOf(FleetBackend backend, String agent) async {
    try {
      return (await backend.agentsOn()).agents.where((each) => each.name == agent).firstOrNull?.label ?? '';
    } on Exception {
      return '';
    }
  }

  static Future<DiscussionChoice?> _asOrdered(Machine machine, String project, PlanningTaskOrder task) async =>
      (agent: task.agent, model: task.model);

  // A start that went through answers CREATE, RESUME or RERUN; an older Porelo bringing a task back answers no action, exit 0.
  // One that made its task and then failed answers its action with an exit code other than 0: no task stands.
  static bool _started(StartProgress answer) => switch ((answer.action, answer.exitCode)) {
    (_, final code?) when code != 0 => false,
    (null, final code) => code == 0,
    (final action?, _) => action.starts,
  };
}

/// How the window tells one end of a task's agent from another: when it ended, whether it finished, what it left.
/// Kept as a short line, whatever the machine wrote into its time.
String plannedEndKey(AgentEnded ended) {
  final key = '${ended.at}|${ended.finished}|${ended.unpushed}'.replaceAll(RegExp(r'[\x00-\x1f]'), '?');
  return key.length > 300 ? key.substring(key.length - 300) : key;
}

/// What a refused Start printed, on one line with its last line first: Porelo ends with why the task cannot start,
/// and the lines above it (a table of what it checked) follow after a dash, apart from each other, since the board's
/// line keeps no line breaks.
String reasonFirst(List<String> printed) {
  final lines = [
    for (final line in printed.join('\n').split('\n'))
      if (line.trim().isNotEmpty) line.trim().replaceAll(RegExp(r'\s+'), ' '),
  ];
  if (lines.length < 2) return lines.join();
  return '${lines.last} — ${lines.take(lines.length - 1).join(' · ')}';
}

/// A start's progress as one of the window's operations, made once Start says its first line or step: a start
/// refused before it says anything is said where it was asked for, once, and makes no operation.
class _StartShown {
  _StartShown(this.operations, {required this.title, required this.machine, this.open});

  /// The window's operations as they are when Start says something, none once the window is gone.
  final Operations? Function() operations;
  final String title;
  final String machine;

  /// Opens the operation once made, for a start the person pressed; null for one nobody pressed.
  final void Function(String id)? open;

  StreamController<Object>? _output;

  void add(StartEvent event) {
    final run = operations();
    if (run == null) return;
    var output = _output;
    if (output == null) {
      output = _output = StreamController<Object>();
      final operation = run.run(title: title, machine: machine, output: output.stream);
      open?.call(operation.id);
    }
    output.add(event);
  }

  /// Ends the operation as failed, in the words every start path says [refusal] in.
  void refused(Object refusal) {
    final output = _output;
    if (output == null) return;
    _output = null;
    output.addError(refusal);
    unawaited(output.close());
  }

  /// Ends the operation as done.
  void done() {
    final output = _output;
    _output = null;
    unawaited(output?.close());
  }
}

/// A refusal already in words.
class _Said implements Exception {
  const _Said(this.words);

  final String words;

  @override
  String toString() => words;
}
