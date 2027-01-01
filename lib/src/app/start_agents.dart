import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/client.dart';

import 'agent_sign_in.dart';
import 'chat_choice.dart';
import 'commands.dart' show whyNotStart;
import 'fleet_backend.dart';
import 'lost_contact.dart';
import 'missing_credentials.dart' show MissingCredentialWords;
import 'quiet_after_dispose.dart';
import 'shown_address.dart' show saidShown;
import 'start_refusals.dart' show SignInNeeded, startRefusalWords;
import 'task_names.dart';

/// How far one repository's start has got.
enum AgentStart {
  /// Not started yet.
  waiting,

  /// Sent, and no final reply yet.
  starting,

  /// `Start`'s final reply created or brought back the task.
  started,

  /// `Start` refused it; [AgentRow.refusal] says why.
  refused,
}

/// One repository of the project, and the agent its `project.yml` names for it.
class AgentRow {
  /// A row for [repository], whose agent is [agent] (`""` where none is named).
  AgentRow({required this.repository, required this.agent, required this.goesBy});

  /// The repository the agent works in.
  final String repository;

  /// The agent named for it, by the name `Agents` reports; empty where none is named.
  final String agent;

  /// The name the machine gives that agent, verbatim.
  final String goesBy;

  /// Whether the person kept it in the start.
  bool chosen = true;

  /// Its agent's attended task in this repository, running or stopped, or null.
  Task? existing;

  /// Why it cannot be started at all, or null when it can.
  String? cannot;

  /// What to call the task: the existing one's name, or a new one made from the repository's.
  String name = '';

  /// Whether work can start for it, as the machine answers; null until asked, and from a machine too old to say.
  Readiness? readiness;

  /// Whether the machine was asked whether it can start, answered or not.
  bool asked = false;

  /// Why the machine could not say whether it can start, in words; asked again from the sign-in step.
  String? askProblem;

  /// How far its start has got.
  AgentStart state = AgentStart.waiting;

  /// Why `Start` refused it, in words.
  String? refusal;

  /// The machine's name for the agent, or the agent's own where the machine gives none.
  String get who => goesBy.isNotEmpty ? goesBy : agent;

  /// Whether its project file names an agent for it.
  bool get namesAnAgent => agent.isNotEmpty;

  /// Whether its agent runs already, and is not started again.
  bool get runs => existing?.running ?? false;

  /// Whether a stopped task is brought back rather than a new one started.
  bool get continues => existing != null && !runs;

  /// Whether it is started when the person agrees: **never once it has been**, so going back and agreeing again
  /// starts nothing twice.
  bool get toStart => chosen && startable;

  /// Whether it could be started at all, chosen or not: its agent named and installed, not running, and not
  /// started or starting from here already.
  bool get startable =>
      namesAnAgent && cannot == null && !runs && state != AgentStart.started && state != AgentStart.starting;

  /// Whether its agent has nothing to sign in with yet.
  bool get needsASignIn =>
      toStart && const <String>{'CREDENTIAL_MISSING', 'CREDENTIAL_UNUSABLE'}.contains(readiness?.outcome.name);

  /// Why the machine says it cannot start now, in its words, or null where it can or did not say.
  ///
  /// **Every answer but ready holds the start**: a locked vault or an unknown outcome never reads as ready.
  String? get held {
    final answer = readiness;
    if (!toStart || answer == null || answer.ready) return null;
    return saidShown(answer.detail.isNotEmpty ? answer.detail : answer.outcome.name.toLowerCase().replaceAll('_', ' '));
  }

  /// One line on what happens to it, for the summary.
  String get plan {
    final name = existing?.shownInItsProject ?? this.name;
    if (!namesAnAgent) return '$repository names no agent';
    if (cannot != null) return '$who in $repository is not started: $cannot';
    if (runs) return '$who runs already, as ${existing!.shownInItsProject}';
    if (!chosen) return '$repository is left out';
    if (state == AgentStart.started) return continues ? '$who continued $name' : '$who started as $name';
    return continues ? '$who continues $name' : '$who starts as $name in $repository';
  }
}

/// Starting an attended task for each of a project's repositories that names an agent, with that agent.
///
/// The long-running agents of their repositories, each with its session: every task is `AGENT`, with
/// no prompt. One that runs is left alone, a stopped one is brought back, and a refusal is that row's
/// answer alone.
class StartAgents extends ChangeNotifier with QuietAfterDispose, ChatChoice {
  /// Constructor: the sign-in it walks through asks again once the machine says signed in.
  StartAgents() {
    signing
      ..onSignedIn = _signedInOne
      ..addListener(notifyListeners);
  }

  @override
  void dispose() {
    signing
      ..removeListener(notifyListeners)
      ..dispose();
    super.dispose();
  }

  /// The sign-in of the agent signed in now, one after another, on the machine it was opened on.
  final SigningIn signing = SigningIn();

  /// Whether the machine has sign-ins of its own: null until it answered, false from one older than them, where the
  /// sign-in is the agent's own login in a terminal, as before.
  bool? signsIn;

  /// What the machine said of each agent to start, asked once for all of them; empty until it answered.
  Map<String, AgentSignIn> signIns = const <String, AgentSignIn>{};

  /// Why the machine could not say which agents are signed in, in words, or null.
  String? signInsProblem;

  /// The agents of the rows to start, once each, that the machine does not say are signed in, in row order: **and
  /// those it lists signed in while its answer for a start says what they sign in with is missing**, which wins. One
  /// the machine cannot say of is not among them where its answer for each of its starts says work can start.
  List<String> get agentsToSignIn => signsIn != true
      ? const <String>[]
      : <String>{
          for (final row in toStart)
            if ((!(signIns[row.agent]?.signedIn ?? false) && !_startDecides(row.agent)) || row.needsASignIn) row.agent,
        }.toList();

  /// Whether the machine cannot say whether [agent] is signed in, and says each of its starts can start: that answer
  /// decides.
  bool _startDecides(String agent) =>
      const <String>{'CANNOT_SAY', 'NO_PROVIDER'}.contains(signIns[agent]?.state) && _startSaysReady(agent);

  /// Whether the machine's answer says work can start for every row of [agent] to start.
  bool _startSaysReady(String agent) {
    final its = toStart.where((each) => each.agent == agent);
    return its.isNotEmpty && its.every((each) => each.readiness?.ready ?? false);
  }

  /// Whether the machine's answer for a start of [agent] says what it signs in with is missing.
  bool _heldByCanStart(String agent) => toStart.any((each) => each.agent == agent && each.needsASignIn);

  /// Whether the sign-ins hold every start: one not answered, not signed in, or still out. **Every answer but signed
  /// in holds it**; a machine older than sign-ins of its own holds nothing here.
  bool get signInsHold =>
      signsIn == null ||
      (signsIn! && (signInsProblem != null || agentsToSignIn.isNotEmpty || signing.starting || signing.waiting));

  /// Asks the machine once, for all its agents, whether each is signed in there.
  Future<void> _askSignIns(FleetBackend backend, int opening) async {
    signsIn = null;
    signInsProblem = null;
    signIns = const <String, AgentSignIn>{};
    try {
      final listed = await backend.agentSignIns();
      if (opening != _opened) return;
      signsIn = true;
      signIns = <String, AgentSignIn>{for (final each in listed) each.agent: each};
    } on FeatureNotSupported {
      if (opening == _opened) signsIn = false;
    } on Disconnected catch (lost) {
      if (opening != _opened) return;
      signsIn = true;
      signInsProblem = lostContact(lost);
    } on Exception catch (failed) {
      if (opening != _opened) return;
      signsIn = true;
      signInsProblem = switch (failed) {
        DaemonRefusal(:final parameters, :final name) =>
          'The machine could not say which agents are signed in: '
              '${saidShown('${parameters['message'] ?? parameters['detail'] ?? name}')}',
        _ => 'The machine could not say which agents are signed in: $failed',
      };
    }
    _nextSignIn();
  }

  /// Puts the first agent still to sign in up for its sign-in; **none is started without a press**, and the next
  /// only once the one before is signed in.
  void _nextSignIn() {
    final machine = _machine;
    final toSignIn = agentsToSignIn;
    final current = signing.agent;
    if (current != null && (signing.running || signing.starting)) {
      if (toSignIn.contains(current)) {
        // One out is kept until it ended, whichever agent comes first now.
        signing
          ..heldByCanStart = _heldByCanStart(current)
          ..startSaysReady = _startSaysReady(current);
        return notifyListeners();
      }
      // Its repository was left out: the wait is dropped, and its sign-in goes on on the machine, which is said.
      left = signing.leave() ?? left;
      signing.forget();
    }
    final next = toSignIn.firstOrNull;
    if (machine == null || next == null) {
      if (signing.agent != null && !signing.running) signing.forget();
      notifyListeners();
      return;
    }
    if (signing.agent != next) {
      final label = agents.where((each) => each.name == next).firstOrNull?.label ?? '';
      final said = signIns[next];
      if (said == null) {
        signing.unsaid(machine, next, label: label);
      } else {
        signing.take(machine, said, label: label);
      }
    }
    signing
      ..heldByCanStart = _heldByCanStart(next)
      ..startSaysReady = _startSaysReady(next);
    notifyListeners();
  }

  /// One agent signed in, or one the machine cannot say of: kept as the sign-in ended, whether each row can start
  /// asked again, and the next put up.
  Future<void> _signedInOne() async {
    final agent = signing.agent;
    final opening = _opened;
    if (agent != null) {
      signIns = <String, AgentSignIn>{...signIns, agent: AgentSignIn(agent: agent, state: signing.state ?? '')};
    }
    final machine = _machine;
    if (machine != null) await _askAll(machine, opening);
    if (opening == _opened) _nextSignIn();
  }

  /// What to say of a sign-in left when the wizard closed, or null where none runs.
  String? left;

  /// The project its agents are started in, or null while nothing is open.
  Project? project;

  /// One row per repository work starts in, in the project's order.
  List<AgentRow> rows = const <AgentRow>[];

  /// The agents installed on the machine.
  List<Agent> agents = const <Agent>[];

  /// Whether the machine is being read.
  bool busy = false;

  /// Why the machine could not say which agents and tasks it has, in words.
  String? problem;

  /// Why the machine could not say whether a row to start can start: the first such row's words.
  String? get askProblem => toStart.map((each) => each.askProblem).nonNulls.firstOrNull;

  FleetBackend? _machine;

  /// Counts the openings, so an answer about an earlier one never lands in a later one.
  int _opened = 0;

  /// Why the agents of [project] cannot be started at one click, or null when they can.
  ///
  /// **Absent is not "none"**: a machine older than a repository's agent says nothing about it, and
  /// the command is not offered empty.
  static String? whyNot(Project? project) {
    if (project == null) return 'no project is selected';
    // Its rows come with its file, so what they name is judged once it is taken.
    if (project.carried) return null;
    if (!project.canBeActedOn) return '${project.name} is not on this machine';
    final repositories = _repositoriesOf(project);
    if (repositories.isEmpty || repositories.any((each) => each.agent == null)) {
      return 'this machine does not say which agent a repository names; it needs a newer Porelo';
    }
    if (repositories.every((each) => each.agent!.isEmpty)) {
      return 'no repository of ${project.name} names an agent in its project.yml';
    }
    if (repositories.every((each) => each.agent!.isEmpty || each.carriedHere == false)) {
      return 'this machine does not carry any repository of ${project.name} that names an agent';
    }
    return null;
  }

  static List<Repository> _repositoriesOf(Project project) => <Repository>[
    for (final name in project.workRepositories)
      project.repositoryStates.where((each) => each.name == name).firstOrNull ?? Repository(name: name),
  ];

  @override
  bool get offersChats => _offered?.offers(PoreloFunction.messaging) ?? true;

  /// What the machine opened on said it offers; null while it never said.
  ContractCapabilities? _offered;

  @override
  bool get takesNoChat => project?.securityClass == 'offline';

  /// Whether a new task was started from here: the rest join its chat, so all of them are in one.
  bool get _startedOne => rows.any((each) => each.state == AgentStart.started && !each.continues);

  @override
  String? get chatLocked =>
      super.chatLocked ?? (_startedOne ? 'A task was started already: the chat stays the same for the rest.' : null);

  @override
  void talkIn(String name) {
    if (chatLocked == null) super.talkIn(name);
  }

  @override
  String? get chatsOf => project?.name;

  @override
  List<Task> tasksListed = const <Task>[];

  /// What happens to [row], and the chat it stays in where that is not the one chosen.
  String planOf(AgentRow row) {
    final kept = row.existing?.conversation;
    if (!row.toStart || !row.continues || !offersChats || takesNoChat || chatProblem != null || kept == chatNamed) {
      return row.plan;
    }
    return kept == null ? '${row.plan} and stays in no chat' : '${row.plan} and keeps its chat "$kept"';
  }

  /// The rows that are started when the person agrees.
  Iterable<AgentRow> get toStart => rows.where((each) => each.toStart);

  /// Each agent with nothing to sign in with yet, once, as the machine lists it; a row whose agent it
  /// does not list is not started at all.
  List<Agent> get signInsNeeded {
    final names = <String>{
      for (final row in rows)
        if (row.needsASignIn) row.agent,
    };
    return agents.where((each) => names.contains(each.name)).toList();
  }

  /// Whether every row to start has been answered in the latest round of asking.
  bool get asked => !busy && _asking == 0 && toStart.every((each) => each.asked);

  /// How many rounds of asking are still out.
  int _asking = 0;

  /// Counts the rounds of asking, so an answer from an earlier round never lands in a later one.
  int _round = 0;

  /// The rows the machine says cannot start now for another reason than a sign-in, with its words.
  Iterable<AgentRow> get held => rows.where((each) => each.held != null && !each.needsASignIn);

  /// What the machine's vault lacks beside the agents, from the answers for the rows to start, each once: **it
  /// holds no start back**, and is said beside them.
  List<MissingCredential> get missing {
    final seen = <(String, String)>{};
    return <MissingCredential>[
      for (final row in toStart)
        for (final each in row.readiness?.missing ?? const <MissingCredential>[])
          if (seen.add(each.identity)) each,
    ];
  }

  /// What is still to be said of the runtime of a new task to start, each once: a task brought back is no first one.
  List<RuntimeNotice> get runtimeNotices {
    final seen = <String>{};
    return <RuntimeNotice>[
      for (final row in toStart)
        if (!row.continues)
          if (row.readiness?.runtimeNotice case final notice? when seen.add(notice.id)) notice,
    ];
  }

  /// Whether a start is under way.
  bool get starting => rows.any((each) => each.state == AgentStart.starting);

  /// Whether every row that was to start has its final answer.
  bool get answered =>
      rows.where((each) => each.state != AgentStart.waiting).isNotEmpty &&
      rows.every((each) => each.state != AgentStart.starting) &&
      !_running;

  bool _running = false;

  /// Opens it on [project]: reads the agents and tasks of the machine, and asks for each row whether it can start.
  Future<void> open(FleetBackend backend, Project project) async {
    final opening = ++_opened;
    // Nothing of an opening before: its sign-in goes on on the machine, and only its wait is dropped.
    left = signing.leave() ?? left;
    signing.forget();
    signsIn = null;
    signIns = const <String, AgentSignIn>{};
    signInsProblem = null;
    _machine = backend;
    this.project = project;
    _offered = backend is SaysWhatItOffers ? (backend as SaysWhatItOffers).offered : null;
    chat = '';
    tasksListed = const <Task>[];
    problem = null;
    busy = true;
    _running = false;
    // A round of an opening before never ends this one's: it cannot count itself down once this one began.
    _asking = 0;
    // Nothing is judged before the machine has answered: no row exists until it has.
    rows = const <AgentRow>[];
    agents = const <Agent>[];
    notifyListeners();
    try {
      final listed = await backend.agentsOn();
      final tasks = await backend.tasks();
      if (opening != _opened) return;
      agents = listed.agents;
      tasksListed = tasks;
      rows = <AgentRow>[
        for (final each in _repositoriesOf(project))
          AgentRow(repository: each.name, agent: each.agent ?? '', goesBy: each.goesBy),
      ];
      _match(project, tasks);
      await _askAll(backend, opening);
      if (opening == _opened) await _askSignIns(backend, opening);
    } on Disconnected catch (lost) {
      if (opening == _opened) problem = lostContact(lost);
    } on DaemonRefusal catch (refusal) {
      if (opening == _opened) {
        problem = 'The machine could not say which agents and tasks it has (${refusal.name}).';
      }
    } on Exception catch (failed) {
      // An older machine without `Agents`, among others: said, never let escape an opening nobody awaits.
      if (opening == _opened) problem = 'The machine could not say which agents and tasks it has: $failed';
    } finally {
      if (opening == _opened) {
        busy = false;
        notifyListeners();
      }
    }
  }

  /// Finds each row's attended task and names the new ones, never twice and never a taken name.
  void _match(Project project, List<Task> tasks) {
    final ofTheProject = tasks.where((each) => each.project == project.name).toList();
    final taken = <String>{
      for (final task in ofTheProject)
        if (task.task.isNotEmpty) task.task,
    };
    final notCarried = <String>{
      for (final each in project.repositoryStates)
        if (each.carriedHere == false) each.name,
    };
    for (final row in rows) {
      if (!row.namesAnAgent) continue;
      // The machine's own Porelo says it does not carry it, and would refuse a start there: never chosen, never asked.
      if (notCarried.contains(row.repository)) {
        row
          ..cannot = 'this machine does not carry it'
          ..chosen = false;
        continue;
      }
      final its = ofTheProject
          .where(
            (each) =>
                project.repositoryOf(each) == row.repository &&
                ((each.agent == row.agent && each.mode == Mode.agent) ||
                    // In the first seconds after its start the machine lists it before it says its agent and mode.
                    (each.agent.isEmpty &&
                        each.mode.name.isEmpty &&
                        each.task == suggestedTaskName(row.repository, const {}))),
          )
          .toList();
      row.existing =
          its.where((each) => each.running).firstOrNull ??
          its.where((each) => each.task.isNotEmpty && whyNotStart(each) == null).firstOrNull ??
          its.firstOrNull;
      if (!agents.any((each) => each.name == row.agent)) {
        row.cannot = '${row.agent} is not installed on this machine';
        continue;
      }
      final existing = row.existing;
      if (existing != null) {
        row.name = existing.task;
        if (!existing.running) {
          row.cannot = existing.task.isEmpty
              ? 'the machine does not say its name within the project'
              : whyNotStart(existing);
        }
        continue;
      }
      row.name = suggestedTaskName(row.repository, taken);
      taken.add(row.name);
      row.cannot = taskNameProblem(row.name, project: project.name);
    }
  }

  /// Leaves [repository] out of the start, or takes it in again.
  void choose(String repository, {required bool chosen}) {
    final row = rows.where((each) => each.repository == repository).firstOrNull;
    if (row == null || _running) return;
    row.chosen = chosen;
    if (signsIn == true) _nextSignIn();
    notifyListeners();
    final machine = _machine;
    if (chosen && machine != null && !row.asked && _asking == 0) unawaited(_ask(machine, row, _opened, _round));
  }

  /// Asks the machine again whether each row can start — after somebody signed in or opened the vault.
  ///
  /// **Every row that could start, chosen or not**, and none counts as asked until it is answered again: an
  /// answer from before is never taken for one now.
  ///
  /// **Which agents are signed in is asked again too**, unless a sign-in is out: one that could not be said, as with
  /// a shut vault or a lost connection, is not kept for an answer once it is dealt with.
  Future<void> askAgain() async {
    final machine = _machine;
    if (machine == null) return;
    final opening = _opened;
    await _askAll(machine, opening);
    if (opening == _opened && signsIn != false && !signing.running && !signing.starting) {
      await _askSignIns(machine, opening);
    }
  }

  /// One round of asking about every row that could start, the earlier answers dropped first.
  Future<void> _askAll(FleetBackend backend, int opening) async {
    final round = ++_round;
    final asking = rows.where((each) => each.startable).toList();
    for (final row in asking) {
      row
        ..asked = false
        ..readiness = null
        ..askProblem = null;
    }
    _asking++;
    notifyListeners();
    try {
      for (final row in asking) {
        if (opening != _opened || round != _round) return;
        await _ask(backend, row, opening, round);
      }
    } finally {
      if (opening == _opened) {
        _asking--;
        notifyListeners();
      }
    }
  }

  /// Asks about [row] in [round] of the opening [opening]; an answer for an opening since closed, or for a round
  /// since begun anew, lands nowhere.
  Future<void> _ask(FleetBackend backend, AgentRow row, int opening, int round) async {
    final where = project;
    bool current() => opening == _opened && round == _round;
    if (where == null || !current()) return;
    try {
      final answer = await backend.canStart(
        project: where.name,
        agent: row.agent,
        task: row.continues ? null : row.name,
        repository: row.repository,
      );
      if (current()) row.readiness = answer.naming(row.agent);
    } on FeatureNotSupported {
      // A machine older than `CanStart`: nothing is claimed either way, and `Start` answers.
    } on Disconnected catch (lost) {
      if (current()) row.askProblem = lostContact(lost);
    } on DaemonRefusal catch (refusal) {
      if (current()) row.askProblem = _couldNotSay(refusal);
    } on Exception catch (failed) {
      if (current()) row.askProblem = 'The machine could not say whether work can start: $failed';
    }
    if (!current()) return;
    row.asked = true;
    notifyListeners();
  }

  /// Starts every row to start, one after another, each answered once its task exists.
  ///
  /// **Nothing reads as started before `Start`'s final reply**, a refusal stays that row's answer while the
  /// next one is started, and **nothing more is sent once the wizard is closed**.
  Future<void> startAll() async {
    final machine = _machine;
    final where = project;
    if (machine == null || where == null || _running) return;
    // Never past a hold: the wizard does not offer this then, and nothing else may start around it.
    if (!asked || askProblem != null || signInsNeeded.isNotEmpty || held.isNotEmpty || signInsHold) return;
    final opening = _opened;
    final chat = chatNamed;
    _running = true;
    notifyListeners();
    try {
      for (final row in toStart.toList()) {
        if (opening != _opened) return;
        row
          ..state = AgentStart.starting
          ..refusal = null;
        notifyListeners();
        // A task brought back stays where it is, and the machine refuses it another chat.
        final conversation = row.continues ? null : chat;
        String? lastLine;
        try {
          await for (final event in machine.startTask(
            task: row.name,
            project: where.name,
            agent: row.agent,
            mode: Mode.agent,
            repository: row.repository,
            now: true,
            conversation: conversation,
            runtimeNoticeShown: row.continues ? null : row.readiness?.runtimeNotice?.id,
          )) {
            if (event is StartLine && event.line.trim().isNotEmpty) lastLine = event.line;
          }
          row.state = AgentStart.started;
        } on Exception catch (refused) {
          final failed = refused is OperationFailed && conversation != null ? refused.ofANamedChat() : refused;
          row
            ..state = AgentStart.refused
            ..refusal = _words(failed, lastLine, machine: machine.label, agents: agents);
        }
        if (opening == _opened) notifyListeners();
      }
    } finally {
      if (opening == _opened) {
        _running = false;
        notifyListeners();
      }
    }
  }

  static String _couldNotSay(DaemonRefusal refusal) {
    final said = refusal.parameters['message'] ?? refusal.parameters['detail'];
    return said is String && said.isNotEmpty
        ? 'The machine could not say whether work can start: ${saidShown(said)}'
        : 'The machine could not say whether work can start (${saidShown(refusal.name)}).';
  }

  static String _words(Exception refused, String? lastLine, {required String machine, required List<Agent> agents}) {
    final said = switch (refused) {
      DaemonRefusal(:final parameters) when parameters['message'] is String => parameters['message'] as String,
      SignInNeeded(:final agent) => startRefusalWords(
        refused.labelled(agents.where((each) => each.name == agent).firstOrNull?.label ?? ''),
        machine: machine,
      ),
      _ => startRefusalWords(refused, machine: machine),
    };
    // The final reply carries only a code; what was printed before it is why.
    return refused is OperationFailed && lastLine != null ? '$said $lastLine' : said;
  }

  /// Closes it.
  void close() {
    left = signing.leave() ?? left;
    signing.forget();
    signsIn = null;
    signIns = const <String, AgentSignIn>{};
    signInsProblem = null;
    _opened++;
    _running = false;
    busy = false;
    problem = null;
    _asking = 0;
    project = null;
    chat = '';
    tasksListed = const <Task>[];
    rows = const <AgentRow>[];
    agents = const <Agent>[];
    _machine = null;
    notifyListeners();
  }
}
