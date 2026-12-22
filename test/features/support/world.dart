import 'package:porelo_block/porelo_block.dart' show Block, BlockHost, BlockPlace;
import 'package:porelo_block/testing.dart' show FakeBlock;
import 'package:porelo_frontend/src/app/block_window.dart';
import 'package:porelo_frontend/src/app/organization_source.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'carrying.dart';
import '../../support/capabilities.dart';
import '../../support/fake_sources.dart';
import '../../support/session_recording.dart';
import 'legacy_forge_key.dart';
export 'legacy_forge_key.dart';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/egress.dart' as contract;
import 'package:porelo_contracts_daemon/gate.dart' as contract;
import 'package:porelo_contracts_daemon/messaging.dart' as contract;
import 'package:porelo_contracts_daemon/task_care.dart' as contract;
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_contracts_daemon/task_history.dart' as contract;
import 'package:porelo_contracts_daemon/vault.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/homeserver_forwards.dart';
import 'package:porelo_frontend/src/app/forge.dart';
import 'package:porelo_frontend/src/app/forge_connection.dart';
import 'package:porelo_frontend/src/app/project_workspace.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/host_keys.dart';
import 'package:porelo_frontend/src/app/machine_setup.dart';
import 'package:porelo_frontend/src/app/egress.dart';
import 'package:porelo_frontend/src/app/agent_inventory.dart';
import 'package:porelo_frontend/src/app/emergency_stop.dart';
import 'package:porelo_frontend/src/app/start_work.dart';
import 'package:porelo_frontend/src/app/project_deletion.dart';
import 'package:porelo_frontend/src/app/pty.dart';
import 'package:porelo_frontend/src/app/session.dart';
import 'package:porelo_frontend/src/app/vault.dart';
import 'package:porelo_frontend/src/app/device_key.dart';
import 'package:porelo_frontend/src/app/tunnel.dart';
import 'package:porelo_frontend/src/app/widening.dart';
import 'package:porelo_frontend/src/app/work_held.dart';
import 'package:porelo_frontend/src/app/gate.dart';
import 'package:porelo_frontend/src/app/authentication.dart';
import 'package:porelo_frontend/src/app/backups.dart';
import 'package:porelo_frontend/src/app/host_readiness.dart';
import 'package:porelo_frontend/src/app/logs.dart';
import 'package:porelo_frontend/src/app/links.dart';
import 'package:porelo_frontend/src/app/login_forward.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/narrowing.dart';
import 'package:porelo_frontend/src/app/connections.dart';
import 'package:porelo_frontend/src/ui/choice_field.dart';
import 'package:porelo_frontend/src/app/newer_version.dart';
import 'package:porelo_frontend/src/app/where_you_were.dart';
import 'package:porelo_frontend/src/app/notifications.dart';
import 'package:porelo_frontend/src/app/operations.dart';
import 'package:porelo_frontend/src/app/host_access.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/identity.dart' show IdentityModel;
import 'package:porelo_frontend/src/ui/porelo_app.dart';
import 'package:porelo_frontend/src/ui/start_work_view.dart' show StartWorkDialog;

import 'planning.dart' show WindowPlanningSource, planningFixture;

import 'package:porelo_planning/planning_fake.dart' show MockPlanningClient;
import 'package:porelo_planning/src/block/local_planner.dart' show LocalPlanner;
import 'package:porelo_planning/porelo_planning.dart';
import 'package:porelo_planning/src/plans.dart' show PlannerSource, PlanningProvider;
import 'package:porelo_contracts_planner/planner.dart' show ProjectRow, ProjectRowState;
import 'package:porelo_frontend/src/wire/limit_factors.dart';

import '../../support/said.dart';

/// A backend that answers whatever a scenario needs it to.
///
/// Not the mock daemon, and the difference is the point: the mock daemon proves the *client*
/// over a real socket, and it lives in `test/client` where the wire is what is being judged.
/// This proves the *frame*, which is judged on what a person sees — including when the backend
/// refuses, has no `Watch`, or goes away. A widget test runs on a fake clock and real socket
/// input never completes under it, so the frame has to be reachable without one.
/// An organization that lists every project on the machine as registered there alone.
class EveryProjectLocal implements OrganizationSource {
  @override
  Future<List<ListedProject>> myProjects() async => <ListedProject>[
    for (final project in World.fleet.projects) ListedProject(name: project.name, source: 'local'),
  ];

  @override
  Future<bool> handTokenTo(String host) async => false;

  @override
  Future<OrganizationView> read() async =>
      const OrganizationView(name: 'none', keptIn: '', vouchedBy: '', revision: 'r1', me: 'me');

  @override
  Future<ProjectView> readProject(String project) async => ProjectView(name: project, revision: 'r1');

  @override
  Future<ProjectInitDraft> readProjectInit(String checkout, {String? project, String? name, String? upstream}) async =>
      throw const OrganizationRefused('No checkout draft was supplied.');

  @override
  Future<List<OrganizationKey>> myKeys() async => const <OrganizationKey>[];

  @override
  Future<void> apply(OrganizationWrite write) async {}
}

/// A credential declaration as the backend was asked it.
typedef AskedDeclaration = ({
  String id,
  CredentialInstance instance,
  CredentialException? exception,
  CredentialHolder holder,
  String? account,
  String kind,
  String? source,
  String? location,
  String? fromFile,
});

class FakeBackend implements FleetBackend, ChecksCommitSignatures, ReadsHolds, SaysWhatItOffers {
  /// Constructor taking what the machine has on it.
  FakeBackend(this._tasks);

  /// Runs the tasks of story work started on this machine's planning, as the machine runs what it started.
  void tookStoryWork(String project, Map<String, dynamic> work) {
    final participants = (work['tasks'] as List).cast<Map<String, dynamic>>();
    // A machine names a task by the container Start made; its name within the project stands beside it.
    final names = participants.map((task) => task['containerId']).toSet();
    final coordinator = work['coordinator'];
    if (coordinator is String) names.add(coordinator);
    _tasks = [
      ..._tasks.where((task) => task.project != project || !names.contains(task.name)),
      for (final task in participants)
        Task.from(
          said(contract.Task.fromJson, {
            ...task,
            'name': task['containerId'],
            'project': project,
            'running': task['atWork'],
            'mode': task['mode'] == 'AGENT' ? 'SHELL' : task['mode'],
          }),
        ),
      if (coordinator is String)
        _tasks.where((task) => task.project == project && task.name == coordinator && task.running).firstOrNull ??
            Task.from(
              said(contract.Task.fromJson, {'name': coordinator, 'project': project, 'running': true, 'mode': 'SHELL'}),
            ),
    ];
    _changes.add(_tasks);
  }

  List<Task> _tasks;
  final _changes = StreamController<List<Task>>.broadcast();

  /// What `Info` answers.
  ServiceInfo whatItIs = ServiceInfo(
    product: 'Porelo',
    version: '0.1.0-mock',
    vendor: 'fuin.org',
    contracts: const <String>['TaskControl'],
    capabilities: offersEverything,
  );

  @override
  ContractCapabilities? get offered => whatItIs.capabilities;

  /// Has it offer only [functions] beside the core.
  void offersOnly(Set<String> functions) => whatItIs = ServiceInfo(
    product: whatItIs.product,
    version: whatItIs.version,
    vendor: whatItIs.vendor,
    contracts: whatItIs.contracts,
    capabilities: ContractCapabilities(functions: functions, protections: whatItIs.capabilities.protections),
  );

  /// Every call of a function it does not offer that reached it, as a Porelo answers it for the window: that it has none.
  final List<String> askedBeyond = <String>[];

  bool _lacks(String function, String call) {
    if (whatItIs.capabilities.offers(function)) return false;
    askedBeyond.add(call);
    return true;
  }

  void _mustOffer(String function, String call) {
    if (_lacks(function, call)) throw FeatureNotSupported(call);
  }

  /// Set to refuse [open], the way a machine with no daemon on it does.
  Disconnected? absent;

  /// Set to refuse [watch], the way a backend older than `Watch` does.
  bool withoutWatch = false;

  /// What the most recent [startTask] is printing into.
  ///
  /// The scenario drives it: a line at a time, ended when the scenario says so. Nothing here is
  /// on a clock, or a test of a long operation becomes a test of how fast the machine is.
  late StreamController<Object> launch;

  /// How many launches have been asked for, and with what.
  final List<bool> launched = <bool>[];

  /// Every launch, as it was asked for. What mode and prompt went down the socket is the whole
  /// of it — a screen that offered one and sent another would be wrong invisibly.
  final List<({String? task, String? project, String? agent, Mode? mode, String? prompt, String? repository})> starts =
      <({String? task, String? project, String? agent, Mode? mode, String? prompt, String? repository})>[];

  /// Whether each launch asked to be answered once its task exists, rather than after its build.
  final List<bool?> startedNow = <bool?>[];

  /// The time limit each start was given, absent for a session.
  final List<int?> startedMinutes = <int?>[];

  /// Whether each start asked for a task without a gate, a start of a listed task among them.
  final List<bool> startedNoGate = <bool>[];

  /// The kind of reading alone each start named.
  final List<({bool readOnly, bool allRepositories})> startedReading = <({bool readOnly, bool allRepositories})>[];

  /// Whether each `CanStart` asked about a task without a gate.
  final List<bool> askedNoGate = <bool>[];

  /// As a machine does: a start without a gate names no repository.
  void _onlyOneOf(bool noGate, String? repository) {
    if (noGate && repository != null) throw StateError('a repository beside noGate');
  }

  /// The branch each start named as a checkout's, null where it named none.
  final List<String?> startedFrom = <String?>[];

  /// The model each start named, null where it named none.
  final List<String?> startedModels = <String?>[];

  /// What `Agents` answers, and what could not be read.
  List<Agent> theAgentsItHas = <Agent>[
    Agent.from(
      said(contract.Agent.fromJson, const <String, dynamic>{
        'name': 'an-agent',
        'label': 'An Agent',
        'binary': '/usr/bin/an-agent',
        'version': '2.4.0',
        'from': '/usr/share/porelo/agents/an-agent.yml',
        'allowedDomains': <String>['api.anthropic.com'],
        'refusedDomains': <String>['telemetry.example.test'],
        // What its commits are attributed to. The second agent has none, which is what an agent
        // installed by a Porelo older than the field answers — a state to render, not a blank.
        'commitsAs': <String, dynamic>{'name': 'An Agent', 'email': 'an-agent@porelo.invalid'},
        'artifacts': <Map<String, dynamic>>[
          <String, dynamic>{
            'url': 'https://example.test/an-agent-2.4.0.tar.gz',
            'sha256': '3b1f8e2a9c4d5067a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718',
            'target': '/opt/an-agent',
            'unverified': false,
            'reason': '',
          },
        ],
      }),
    ),
    Agent.from(
      said(contract.Agent.fromJson, const <String, dynamic>{
        'name': 'other-agent',
        'label': 'Another Agent',
        'binary': '/usr/bin/other-agent',
        'version': '',
        'from': '/etc/porelo/agents/other-agent.yml',
        'allowedDomains': <String>['api.example.test'],
        'artifacts': <Map<String, dynamic>>[
          <String, dynamic>{
            'url': 'https://example.test/other-agent-latest.tar.gz',
            'sha256': '',
            'target': '/opt/other-agent',
            'unverified': true,
            'reason': 'upstream publishes no digest for the rolling build',
          },
        ],
      }),
    ),
  ];

  /// Binaries installed and never started, because another copy wins.
  List<ShadowedAgent> theAgentsItNeverUses = const <ShadowedAgent>[];

  /// Agents that could not be read, and why.
  Map<String, String> theAgentsItCannotRead = const <String, String>{};

  @override
  Future<AgentsOnTheMachine> agentsOn() async {
    if (agentsTake > Duration.zero) await Future<void>.delayed(agentsTake);
    return (agents: theAgentsItHas, failures: theAgentsItCannotRead, shadowed: theAgentsItNeverUses);
  }

  /// The models each provider offers the machine, by provider; one not named offers none it can list.
  Map<String, List<OfferedModel>> theModelsItOffers = const <String, List<OfferedModel>>{};

  /// The error the machine throws for a provider's model list, where set, instead of the list.
  Object? offeredModelsFail;

  /// Holds each model list until the scenario completes it; null while it answers at once.
  Completer<void>? offeredModelsHeld;

  @override
  Future<OfferedModels> modelsOn(String provider, {String? agent}) async {
    _mustOffer(PoreloFunction.agents, 'Models');
    if (offeredModelsHeld case final held?) await held.future;
    if (offeredModelsFail case final failure?) throw failure;
    return switch (theModelsItOffers[provider]) {
      final models? => (models: models, from: 'provider'),
      null => (models: const <OfferedModel>[], from: 'none'),
    };
  }

  /// How long the machine takes to say which agents it has.
  Duration agentsTake = Duration.zero;

  /// How long the machine takes to answer what a view reads when it opens: what a project may reach, its
  /// backups, its gate and a push there, a room's members, the destinations and what Default holds.
  Duration readsTake = Duration.zero;

  /// What those reads throw instead of answering: something no handler names, as a fault in the window would.
  Object? readsFail;

  Future<void> _answering() async {
    if (readsTake > Duration.zero) await Future<void>.delayed(readsTake);
    if (readsFail case final fault?) throw fault;
  }

  @override
  String get label => 'mock';

  @override
  Future<ServiceInfo> open() async {
    final later = answersLater;
    if (later != null) await later.future;
    final refusal = absent;
    if (refusal != null) throw refusal;
    return whatItIs;
  }

  /// Set to make the next [open] wait until the scenario completes it; until then, what is asked
  /// of it is refused as the real backend refuses it before its socket answered.
  Completer<void>? answersLater;

  void _mustHaveAnswered() {
    final later = answersLater;
    if (later != null && !later.isCompleted) throw StateError('open() has not answered yet');
  }

  @override
  Future<List<Task>> tasks() async {
    if (holdsNow != null) _holds.add(holdsNow!);
    return _tasks;
  }

  final _holds = StreamController<HostHolds>.broadcast(sync: true);

  /// What this machine says of its holds; null says nothing, as a machine that does not know the field.
  HostHolds? holdsNow;

  /// Says [holds] from now on, to a window that watches: a hold set or lifted is pushed.
  void sayHolds(HostHolds? holds) {
    holdsNow = holds;
    if (holds != null) _holds.add(holds);
  }

  @override
  Stream<HostHolds> get holdsSeen => _holds.stream;

  /// Each lift asked for, by kind and id.
  final lifts = <(String kind, String id)>[];

  /// What a lift does instead of lifting, where set: it throws what it throws.
  Object? liftFails;

  /// Called by a lift that is not refused, with the hold's id.
  void Function(String id)? whenLifted;

  @override
  Future<List<String>> liftStartsHold(String kind, String id) async {
    lifts.add((kind, id));
    if (liftFails != null) throw liftFails!;
    whenLifted?.call(id);
    return const [];
  }

  /// What `Projects` answers. Assembled by the daemon, so a scenario sets it rather than the
  /// interface deriving it.
  List<Project> theProjectsItHas = <Project>[
    Project.from(
      said(contract.Project.fromJson, <String, dynamic>{
        'name': 'checkout',
        'securityClass': 'guarded',
        'file': '/srv/checkout/project.yml',
        'mirror': '/srv/checkout/.porelo/mirror',
        'lastUsed': DateTime.now().toUtc().subtract(const Duration(minutes: 4)).toIso8601String(),
        'prepared': true,
        'preparedState': 'READY',
        'behind': 3,
        'behindMeasured': DateTime.now().toUtc().subtract(const Duration(minutes: 20)).toIso8601String(),
        'behindReason': 'MEASURED',
        'pending': 2,
        'tasks': 2,
        'running': 1,
      }),
    ),
    // Listed and not actionable: no task start has recorded a file, or the recorded one moved.
    Project.from(
      said(contract.Project.fromJson, const <String, dynamic>{
        'name': 'unrecorded',
        'securityClass': 'guarded',
        'file': '',
        'mirror': '/srv/unrecorded/.porelo/mirror',
        'lastUsed': '',
        // Nothing has run here, so no image was built and nothing was ever checked.
        'prepared': false,
        'preparedState': 'ABSENT',
        'behindReason': 'NEVER_CHECKED',
        'pending': 1,
        'tasks': 0,
        'running': 0,
      }),
    ),
    Project.from(
      said(contract.Project.fromJson, const <String, dynamic>{
        'name': 'billing',
        'securityClass': 'offline',
        'file': '/srv/billing/project.yml',
        'mirror': '',
        // **Prepared and up to date are different questions**, and this is the pair that shows it:
        // an image is there, and it was built before the project file changed under it.
        'prepared': true,
        'preparedState': 'STALE',
        // Reaches nothing, so nothing was tried. Distinct from zero, which would read as up to date.
        'behindReason': 'OFFLINE',
        'pending': 0,
        'tasks': 2,
        'running': 2,
      }),
    ),
  ];

  /// Answers each repository of every project as [change] makes it, the way a Porelo that says more does.
  void answerRepositories(Repository Function(Project project, Repository repository) change) {
    theProjectsItHas = <Project>[
      for (final project in theProjectsItHas)
        Project(
          name: project.name,
          securityClass: project.securityClass,
          file: project.file,
          mirror: project.mirror,
          pending: project.pending,
          tasks: project.tasks,
          running: project.running,
          prepared: project.prepared,
          preparedState: project.preparedState,
          behind: project.behind,
          behindMeasured: project.behindMeasured,
          behindReason: project.behindReason,
          behindDetail: project.behindDetail,
          repositories: project.repositories,
          repositoryStates: <Repository>[for (final each in project.repositoryStates) change(project, each)],
          credentials: project.credentials,
          credentialsAnswered: project.credentialsAnswered,
          lastUsed: project.lastUsed,
          hostState: project.hostState,
          hostWhy: project.hostWhy,
        ),
    ];
  }

  /// How often the projects were listed, and how often by the time the gate was last decided on.
  int projectsListed = 0;
  int projectsListedAtTheGate = -1;

  /// What listing the projects fails with, in place of an answer. Set by the scenario.
  Object? listingProjectsFails;

  @override
  Future<List<Project>> projects() async {
    projectsListed++;
    if (projectsHeld case final held?) await held.future;
    if (listingProjectsFails case final failure?) throw failure;
    return _projects();
  }

  /// The projects a person's act took here, in order.
  final List<String> taken = <String>[];

  /// What the next `TakeProject` answers in place of taking.
  TakenProject? takeAnswers;

  /// Whether this machine's Porelo has no `TakeProject`.
  bool takesNoProject = false;

  @override
  Future<TakenProject> takeProject(String project) async {
    if (takesNoProject) throw const FeatureNotSupported('TakeProject');
    taken.add(project);
    if (takeAnswers case final answer?) return answer;
    final file = '/home/person/.local/state/porelo/$project/project.yml';
    theProjectsItHas = <Project>[
      for (final each in theProjectsItHas)
        if (each.name == project)
          Project.from(
            said(contract.Project.fromJson, <String, dynamic>{
              'name': project,
              'file': file,
              'securityClass': each.securityClass,
              'prepared': true,
              'repositories': <Map<String, dynamic>>[
                for (final repository in each.repositoryStates) <String, dynamic>{'name': repository.name},
              ],
            }),
          )
        else
          each,
    ];
    return TakenProject(file: file);
  }

  List<Project> _projects() => <Project>[
    for (final each in theProjectsItHas)
      // As Porelo lists it (measured on 254): default names the repositories added to it.
      if (each.name == defaultProject && each.repositories.isEmpty && inDefault.isNotEmpty)
        Project.from(
          said(contract.Project.fromJson, <String, dynamic>{
            'name': defaultProject,
            'securityClass': each.securityClass,
            'file': each.file,
            'repositories': <Map<String, dynamic>>[
              for (final repository in inDefault)
                <String, dynamic>{'name': repository.name, 'own': false, 'upstream': repository.upstream},
            ],
          }),
        )
      else
        each,
  ];

  @override
  Stream<List<Task>> watch() async* {
    if (withoutWatch) throw const FeatureNotSupported('Watch');
    watchesOpened++;
    if (pushesOnOpen) yield _tasks;
    yield* _changes.stream.takeWhile((tasks) => !identical(tasks, _watchEnded));
  }

  /// How often [watch] was opened.
  int watchesOpened = 0;

  /// Whether a watch pushes the work there is as soon as it is opened; a daemon may send nothing until it changes.
  bool pushesOnOpen = true;

  /// Stands for the end of every watch open now, never for a list of work.
  final _watchEnded = <Task>[];

  /// Ends every watch open now with a final reply, as a daemon may: a watch opened afterwards runs as before.
  void endWatch() => _changes.add(_watchEnded);

  @override
  Stream<StartEvent> startTask({
    String? task,
    String? project,
    String? agent,
    bool dryRun = false,
    Mode? mode,
    String? prompt,
    String? model,
    int? maxTurns,
    int? minutes,
    String? repository,
    Map<String, String>? credentials,
    bool? now,
    String? from,
    List<ChosenSource>? sources,
    NewCheckout? newCheckout,
    bool noGate = false,
    bool readOnly = false,
    bool allRepositories = false,
  }) {
    if (project != null && !(sources != null && project == defaultProject)) mustBeAProject(project);
    startedSources.add(sources == null ? null : (sources: sources, checkout: newCheckout!));
    launched.add(dryRun);
    startedNow.add(now);
    startedMinutes.add(minutes);
    startedFrom.add(from);
    _onlyOneOf(noGate || allRepositories, repository);
    if (noGate && (readOnly || allRepositories)) throw StateError('noGate beside a task that only reads');
    startedNoGate.add(noGate);
    startedReading.add((readOnly: readOnly, allRepositories: allRepositories));
    startedModels.add(model);
    starts.add((task: task, project: project, agent: agent, mode: mode, prompt: prompt, repository: repository));
    startedWith.add(credentials ?? const <String, String>{});
    launch = StreamController<Object>();
    return launch.stream.map(
      (event) => switch (event) {
        String() => StartLine(event),
        StartEvent() => event,
        _ => throw ArgumentError.value(event, 'launch'),
      },
    );
  }

  /// Every stop asked for, by task.
  final List<String> stops = <String>[];

  /// Keeps the task listed, stopped: a stop keeps the workspace.
  @override
  Future<Stopped> stopTask(String task) async {
    stops.add(task);
    _tasks = <Task>[
      for (final each in _tasks) each.name == task ? _with(each, running: false, startAction: 'RESUME') : each,
    ];
    _changes.add(_tasks);
    return Stopped.from(
      said(contract.StopAnswer.fromJson, const <String, dynamic>{
        'outcome': 'STOPPED',
        'helpers': 2,
        'surviving': <String>[],
      }),
    );
  }

  /// Whether the machine has sign-ins of its own; false by default, as a machine older than them, where a start goes
  /// as it did before.
  bool signsIn = false;

  /// What `AgentSignIns` says of each agent, set by the scenario and changed by what it is asked; an agent not named
  /// here reads signed in.
  final Map<String, AgentSignIn> signInOf = <String, AgentSignIn>{};

  /// What asking whether agents are signed in fails with, in place of an answer; null while it answers.
  Object? signInsFail;

  /// Holds every `Projects` asked until the scenario completes it; null while it answers at once.
  Completer<void>? projectsHeld;

  /// How often `AgentSignIns` was asked.
  int signInsAsked = 0;

  /// Every `AgentSignInStart` asked, as it was asked.
  final List<({String agent, bool? force, bool? remote})> signInStarts =
      <({String agent, bool? force, bool? remote})>[];

  /// What `AgentSignInStart` fails with, in place of an answer; null while it answers.
  Object? signInStartFails;

  /// The reason every sign-in start **not forced** is refused with, as `SignInRefused`; null while none is.
  String? signInRefusedAs;

  /// Holds every `AgentSignInStart` until the scenario completes it; null while it answers at once.
  Completer<void>? signInStartHeld;

  /// A sign-in started at the machine since the list was read, which the next `AgentSignInStart` answers with
  /// `started` false; null while none is.
  String? runningSinceTheList;

  /// Holds every `ProviderModels` until the scenario completes it; null while it answers at once.
  Completer<void>? modelsHeld;

  /// Every `AgentSignInWait` asked, by agent.
  final List<String> signInWaits = <String>[];

  /// The wait asked last, which the scenario ends: nothing here is on a clock.
  StreamController<SignInWaited>? signInWait;

  @override
  Future<List<AgentSignIn>> agentSignIns() async {
    _mustOffer(PoreloFunction.agents, 'AgentSignIns');
    if (!signsIn) throw const FeatureNotSupported('AgentSignIns');
    signInsAsked++;
    if (signInsFail case final failure?) throw failure;
    return <AgentSignIn>[
      for (final each in theAgentsItHas) signInOf[each.name] ?? AgentSignIn(agent: each.name, state: 'SIGNED_IN'),
    ];
  }

  /// What the window completes once it no longer wants the answer to the last sign-in start; null where it gave none.
  Future<void>? signInStartAbandoned;

  /// Starts the agent's login, or answers the one that runs with `started` false: **never a second**, as the
  /// machine does.
  @override
  Future<SignInStarted> agentSignInStart(String agent, {bool? force, bool? remote, Future<void>? abandoned}) async {
    if (!signsIn) throw const FeatureNotSupported('AgentSignInStart');
    signInStarts.add((agent: agent, force: force, remote: remote));
    signInStartAbandoned = abandoned;
    if (signInStartHeld case final held?) await held.future;
    if (signInStartFails case final failure?) throw failure;
    if (signInRefusedAs case final reason? when force != true) {
      throw SignInRefused(
        DaemonRefusal('SignInRefused', <String, dynamic>{
          'agent': agent,
          'reason': reason,
          'detail': 'The agent directory on the machine holds a sign-in of $agent.',
        }),
      );
    }
    final said = signInOf[agent];
    final running = said?.running ?? runningSinceTheList;
    final container = running == null || running.isEmpty ? 'porelo-login-$agent' : running;
    signInOf[agent] = AgentSignIn(agent: agent, state: said?.state ?? 'NOT_SIGNED_IN', running: container);
    return SignInStarted(
      container: container,
      started: running == null,
      attach: <String>['podman', 'attach', container],
    );
  }

  @override
  Stream<SignInWaited> agentSignInWait(String agent) {
    if (!signsIn) return Stream<SignInWaited>.error(const FeatureNotSupported('AgentSignInWait'));
    signInWaits.add(agent);
    final waiting = StreamController<SignInWaited>();
    signInWait = waiting;
    return waiting.stream;
  }

  /// What `ProviderModels` answers, by `project` or `project/repository`, set by the scenario; null as a machine
  /// older than it.
  Map<String, List<ProviderModel>>? modelsOf;

  /// Every `ProviderModels` asked.
  final List<({String project, String? repository})> modelsAsked = <({String project, String? repository})>[];

  @override
  Future<List<ProviderModel>> providerModels(String project, {String? repository}) async {
    _mustOffer(PoreloFunction.projects, 'ProviderModels');
    final models = modelsOf;
    if (models == null) throw const FeatureNotSupported('ProviderModels');
    modelsAsked.add((project: project, repository: repository));
    if (modelsHeld case final held?) await held.future;
    return models['$project/$repository'] ?? models[project] ?? const <ProviderModel>[];
  }

  /// What the next [removeTask] answers. Set by the scenario, so a refusal can be produced without
  /// contriving a task that genuinely holds commits.
  Removed nextRemove = Removed.from(
    said(contract.RemoveAnswer.fromJson, const <String, dynamic>{
      'outcome': 'REMOVED',
      'work': '',
      'rescuedRef': '',
      'removed': true,
      'discarded': 3,
    }),
  );

  /// Every removal asked for, and how it was asked.
  final List<({String task, bool? rescue, bool? force})> removals = <({String task, bool? rescue, bool? force})>[];

  /// Acts on the machine, rather than only answering about it.
  ///
  /// A stand-in that says a task was removed and goes on listing it makes a working interface
  /// look like one where nothing happens. That was found by hand, against the other stand-in,
  /// with every test green — so both of them act now, and a scenario holds this one to it.
  @override
  Future<Removed> removeTask(String task, {bool? rescue, bool? force}) async {
    removals.add((task: task, rescue: rescue, force: force));
    // Held work is said first; a running task that holds nothing is refused as still running.
    final running = _tasks.any((each) => each.name == task && each.running);
    if (running && nextRemove.removed && rescue != true && force != true) {
      return Removed.from(
        said(contract.RemoveAnswer.fromJson, const <String, dynamic>{
          'outcome': 'STILL_RUNNING',
          'work': '',
          'rescuedRef': '',
          'removed': false,
          'discarded': 0,
        }),
      );
    }
    if (nextRemove.removed) {
      _tasks = _tasks.where((each) => each.name != task).toList();
      _changes.add(_tasks);
    }
    return nextRemove;
  }

  /// What the next [startAgain] answers.
  StartProgress nextStart = const StartProgress(
    action: StartAction.resume,
    exitCode: 0,
    helpersStarted: 2,
    helpersRecorded: 2,
  );

  /// Every start of a listed task, by the project file and the name within it that were sent.
  final List<({String project, String task, String? repository})> startedAgain =
      <({String project, String task, String? repository})>[];

  /// Acts like [removeTask]: a task started again goes on listed as running, or a screen that
  /// ignored the answer would pass.
  @override
  Future<StartProgress> startAgain({
    required String project,
    required String task,
    String? repository,
    bool noGate = false,
    bool readOnly = false,
    bool allRepositories = false,
  }) async {
    mustBeAProject(project);
    startedAgain.add((project: project, task: task, repository: repository));
    _onlyOneOf(noGate || allRepositories, repository);
    if (noGate && (readOnly || allRepositories)) throw StateError('noGate beside a task that only reads');
    startedNoGate.add(noGate);
    startedReading.add((readOnly: readOnly, allRepositories: allRepositories));
    // A start that worked answers RESUME, or, as Porelo 199.1 does for a task a restart took down,
    // no action at all with exit 0.
    if (nextStart.action == StartAction.resume || (nextStart.action == null && (nextStart.exitCode ?? 0) == 0)) {
      _tasks = <Task>[
        for (final each in _tasks) each.task == task ? _with(each, running: true, startAction: 'RUNNING') : each,
      ];
      _changes.add(_tasks);
    }
    return nextStart;
  }

  @override
  Future<StartProgress> startOrdered({
    required String project,
    required String repository,
    required String agent,
    required String model,
    required Mode mode,
    required String prompt,
    required StartParts parts,
    String? callerKey,
    void Function(StartEvent event)? onEvent,
    String? result,
    Map<String, String> given = const {},
    String? task,
  }) async {
    startsOrdered.add(callerKey);
    throw UnimplementedError('The planner starts its tasks itself through Porelo; the window starts none.');
  }

  @override
  Future<StartProgress> startDiscussion({
    required String project,
    required String agent,
    required String model,
    required Mode mode,
    required String prompt,
    required StartParts parts,
    String? callerKey,
    void Function(StartEvent event)? onEvent,
  }) async {
    discussed.add((project: project, agent: agent, model: model, mode: mode, prompt: prompt));
    throw UnimplementedError('The planner starts its discussions itself through Porelo; the window starts none.');
  }

  /// Each discussion of an idea this window asked the machine to start, as Start was asked: none, as the planner
  /// starts them.
  final discussed = <({String project, String agent, String model, Mode mode, String prompt})>[];

  @override
  Future<TaskResult> taskResult(String task) =>
      throw UnimplementedError('No scenario asks a task\'s result of this stand-in.');

  @override
  Future<TaskReports> taskReports(String task, {int? after}) async {
    _mustOffer(PoreloFunction.taskReports, 'Reports');
    reportsAsked.add((task, after));
    if (reportsHeld case final held?) await held.future;
    if (reportsRefusal case final refusal?) throw refusal;
    final kept = reportsOf[task] ?? const <TaskReport>[];
    final later = [
      for (final report in kept)
        if (report.seq > (after ?? 0)) report,
    ];
    return TaskReports(
      reports: later.take(reportsPerAnswer).toList(),
      last: reportsLastOf[task] ?? (kept.isEmpty ? 0 : kept.last.seq),
      more: later.length > reportsPerAnswer,
    );
  }

  @override
  Stream<ShownChange> shown(String task) {
    if (_lacks(PoreloFunction.taskReports, 'Shown')) return Stream.error(const FeatureNotSupported('Shown'));
    late final StreamController<ShownChange> watch;
    watch = StreamController<ShownChange>(
      onListen: () {
        (shownWatches[task] ??= <StreamController<ShownChange>>[]).add(watch);
        if (shownRefusal case final refusal?) {
          watch.addError(refusal);
          unawaited(watch.close());
          return;
        }
        watch.add(ShownChange(drafts: List<ShownDraft>.of(draftsOf[task] ?? const <ShownDraft>[]), whole: true));
      },
      onCancel: () => shownWatches[task]?.remove(watch),
    );
    return watch.stream;
  }

  /// The `Shown` watches open, by task.
  final shownWatches = <String, List<StreamController<ShownChange>>>{};

  /// The drafts each task keeps, oldest first.
  final draftsOf = <String, List<ShownDraft>>{};

  /// The last number each task's drafts reached.
  final draftsNumbered = <String, int>{};

  /// Each draft's bytes as the machine sends them, by `<task>/<number>`.
  final draftBytes = <String, Uint8List>{};

  /// What `Shown` answers in place of the drafts, where a scenario sets it.
  Object? shownRefusal;

  /// The drafts whose bytes were asked for, as `<task>/<number>`.
  final draftsRead = <String>[];

  /// [task] shows [draft] with [bytes], and every open `Shown` of it is told.
  void showDraft(String task, ShownDraft draft, List<int> bytes) {
    (draftsOf[task] ??= <ShownDraft>[]).add(draft);
    draftsNumbered[task] = draft.number;
    draftBytes['$task/${draft.number}'] = Uint8List.fromList(bytes);
    for (final watch in List<StreamController<ShownChange>>.of(shownWatches[task] ?? const [])) {
      watch.add(ShownChange(drafts: <ShownDraft>[draft], whole: false));
    }
  }

  /// [task]'s draft [number] is pushed out, and every open `Shown` of it is told.
  void dropDraft(String task, int number) {
    final kept = draftsOf[task] ?? <ShownDraft>[];
    final draft = kept.firstWhere((draft) => draft.number == number);
    kept.remove(draft);
    draftBytes.remove('$task/$number');
    final gone = ShownDraft(
      number: draft.number,
      kind: draft.kind,
      size: draft.size,
      sha256: draft.sha256,
      at: draft.at,
      name: draft.name,
      dropped: true,
    );
    for (final watch in List<StreamController<ShownChange>>.of(shownWatches[task] ?? const [])) {
      watch.add(ShownChange(drafts: <ShownDraft>[gone], whole: false));
    }
  }

  @override
  Future<Uint8List> shownContent(String task, ShownDraft draft) async {
    draftsRead.add('$task/${draft.number}');
    final bytes = draftBytes['$task/${draft.number}'];
    if (bytes == null) {
      throw DaemonRefusal('NoSuchDraft', <String, dynamic>{'task': task, 'number': draft.number});
    }
    return checkedDraftBytes(bytes, draft);
  }

  /// The reports each task made, by its name, oldest first; a test raises the row's `reports` itself.
  final reportsOf = <String, List<TaskReport>>{};

  /// The last number `Reports` answers for a task, where set apart from the reports it still keeps.
  final reportsLastOf = <String, int>{};

  /// What `Reports` is refused with, where set.
  Object? reportsRefusal;

  /// Holds every answer of `Reports` back until it completes, where set.
  Completer<void>? reportsHeld;

  /// How many reports one answer holds.
  int reportsPerAnswer = 100;

  /// Each read of reports, by task and the number it read after.
  final reportsAsked = <(String, int?)>[];

  /// The offer of each ordered task Start was asked for on this machine, in order.
  final List<String?> startsOrdered = [];

  /// Lists [task] as the machine would once a start has brought it up.
  void bringsUp(Task task) {
    _tasks = <Task>[
      for (final each in _tasks)
        if (each.name != task.name) each,
      task,
    ];
    _changes.add(_tasks);
  }

  /// Lists no task in the container [name] any more, as once it was removed.
  void takesAway(String name) {
    _tasks = <Task>[
      for (final each in _tasks)
        if (each.name != name) each,
    ];
    _changes.add(_tasks);
  }

  /// [task] with its running state, and what Start would do to it, changed.
  static Task _with(Task task, {required bool running, required String startAction}) => Task.from(
    said(contract.Task.fromJson, <String, dynamic>{
      ...wire(task),
      'state': running ? 'Up 1 second' : 'Exited (143) 0 seconds ago',
      'running': running,
      'helpers': running ? 2 : 0,
      'activity': running ? 'WORKING' : 'DEAD',
      'startAction': startAction,
    }),
  );

  /// What the next [tailLog] prints into, so the scenario decides when a line arrives.
  late StreamController<List<String>> tailing;

  /// Logs this machine has. What `Logs` answers, and what `Tail` accepts.
  Set<String> theLogsItHas = <String>{'agent.log'};

  /// What each of them holds, for the ones whose names do not say. The daemon's sentence: nothing
  /// at this end composes one, so a log the scenario says nothing about is described by nothing.
  final Map<String, String> whatTheLogsHold = <String, String>{};

  /// Blocked connections, driven by the scenario. Nothing here is on a clock: a question with a
  /// deadline tested against wall time is a flaky test of the one thing that must not be flaky.
  final asking = StreamController<Prompt>.broadcast();

  /// Every answer that was sent, and what it said.
  final List<({String key, bool allow})> decisions = <({String key, bool allow})>[];

  /// Set to refuse the next answer, the way a task that has stopped running does.
  DaemonRefusal? refuseTheAnswer;

  /// Set to answer the next answers with `ok: false` and this reason, the way an answer overtaken by a withdrawn
  /// name is.
  String? notTakenBecause;

  /// Set to hold each answer's reply until it completes, so the stream can settle the question first.
  Completer<void>? holdTheAnswer;

  /// What the next [panic] answers. A scenario sets it to produce a surviving helper, which no
  /// contrived task list can produce on demand.
  Panicked? nextPanic;

  /// Every panic asked for, and whether it was only a preview.
  final List<bool> panics = <bool>[];

  /// Every caption asked for, and what it was.
  final List<({String task, String? label})> labels = <({String task, String? label})>[];

  /// What the next [labelTask] answers. A scenario sets it for a task older than the field.
  Labelled? nextLabel;

  @override
  Future<Labelled> labelTask(String task, {String? label}) async {
    labels.add((task: task, label: label));
    final answer = nextLabel;
    if (answer != null) return answer;
    final caption = label?.trim() ?? '';
    // The caption goes onto the task, so a screen that said it worked and went on showing the old
    // one would be caught here rather than by hand.
    _tasks = <Task>[
      for (final each in _tasks)
        if (each.name == task)
          Task.from(
            said(contract.Task.fromJson, <String, dynamic>{
              'name': each.name,
              'task': each.task,
              'label': caption,
              'project': each.project,
              'securityClass': each.securityClass,
              'state': each.state,
              'running': each.running,
              'helpers': each.helpers,
              'clearance': each.clearance,
              'mode': each.mode.name,
              'prompt': each.prompt,
              'agent': each.agent,
              'workspace': ?each.workspace,
              'rights': ?each.rights,
            }),
          )
        else
          each,
    ];
    _changes.add(_tasks);
    return Labelled(outcome: caption.isEmpty ? 'CLEARED' : 'LABELLED', label: caption);
  }

  /// Every part of a hand-in that arrived: which task, which file, where it started and how long.
  final List<({String task, String name, int offset, int length})> parts =
      <({String task, String name, int offset, int length})>[];

  /// Set to lose the reply to the next part after keeping it, as a cut connection does.
  bool loseTheNextReply = false;

  /// Set to refuse the next hand-in or take-back with this, before anything is kept.
  DaemonRefusal? refuseTheHandIn;

  /// Set to keep every part but never place the file, as a machine that never completes it.
  bool neverPlaces = false;

  final Map<String, ({int bytes, String sha256, List<int> got})> _incoming =
      <String, ({int bytes, String sha256, List<int> got})>{};

  final Map<String, List<HandInEvent>> _handInRecord = <String, List<HandInEvent>>{};

  /// What arrived in a task, by file name, for a scenario to compare with what was read here.
  final Map<String, List<int>> arrived = <String, List<int>>{};

  @override
  Future<HandInPart> handIn(
    String task, {
    required String name,
    required int bytes,
    required String sha256,
    required int offset,
    required List<int> part,
  }) async {
    parts.add((task: task, name: name, offset: offset, length: part.length));
    final refusal = refuseTheHandIn;
    if (refusal != null) {
      refuseTheHandIn = null;
      throw refusal;
    }
    final to = _runningOrRefused(task);
    final limit = to.handInLimit ?? 0;
    if (bytes > limit) {
      throw DaemonRefusal('FileTooLarge', {'bytes': bytes, 'limit': limit});
    }
    final key = '$task/$name';
    var coming = _incoming[key];
    if (coming != null && (coming.bytes != bytes || coming.sha256 != sha256)) {
      throw DaemonRefusal('HandInInProgress', {'name': name, 'received': coming.got.length, 'bytes': coming.bytes});
    }
    coming ??= _incoming[key] = (bytes: bytes, sha256: sha256, got: <int>[]);
    if (offset != coming.got.length) {
      throw DaemonRefusal('PartOutOfOrder', {'name': name, 'received': coming.got.length});
    }
    coming.got.addAll(part);
    if (loseTheNextReply) {
      loseTheNextReply = false;
      throw const Disconnected('the reply never arrived');
    }
    if (coming.got.length < bytes || neverPlaces) return HandInPart(received: coming.got.length);
    _incoming.remove(key);
    final actual = crypto.sha256.convert(coming.got).toString();
    if (coming.got.length != bytes || actual != sha256) {
      throw DaemonRefusal('FileDiffers', {'expected': sha256, 'actual': actual});
    }
    final placed = HandedFile(
      name: name,
      bytes: bytes,
      sha256: sha256,
      at: '2026-10-06T10:00:00Z',
      by: 'somebody',
      run: to.run ?? '',
    );
    final before = to.files ?? const <HandedFile>[];
    final replaced = before.any((each) => each.name == name);
    arrived['$task/$name'] = List<int>.of(coming.got);
    _withFiles(task, [
      for (final each in before)
        if (each.name != name) each,
      placed,
    ]);
    (_handInRecord[task] ??= <HandInEvent>[]).add(HandInEvent(event: replaced ? 'replaced' : 'given', file: placed));
    return HandInPart(received: bytes, file: placed);
  }

  @override
  Future<HandedFile> takeBack(String task, String name) async {
    final refusal = refuseTheHandIn;
    if (refusal != null) {
      refuseTheHandIn = null;
      throw refusal;
    }
    final from = _runningOrRefused(task);
    final files = from.files ?? const <HandedFile>[];
    final file = files.where((each) => each.name == name).firstOrNull;
    if (file == null) {
      throw DaemonRefusal('NoSuchFile', {'task': task, 'name': name});
    }
    _withFiles(task, [
      for (final each in files)
        if (each.name != name) each,
    ]);
    (_handInRecord[task] ??= <HandInEvent>[]).add(HandInEvent(event: 'taken back', file: file));
    return file;
  }

  @override
  Future<List<HandInEvent>> handIns(String task) async {
    _mustOffer(PoreloFunction.taskFiles, 'HandIns');
    return List<HandInEvent>.of(_handInRecord[task] ?? const <HandInEvent>[]);
  }

  Task _runningOrRefused(String task) {
    final found = _tasks.where((each) => each.name == task).firstOrNull;
    if (found == null) throw DaemonRefusal('NoSuchTask', {'task': task});
    if (!found.running) throw DaemonRefusal('NotRunning', {'task': task});
    return found;
  }

  /// Puts [files] onto [task], every other field kept, and tells whoever watches.
  void _withFiles(String task, List<HandedFile> files) {
    _tasks = <Task>[
      for (final each in _tasks)
        if (each.name == task) withHandIn(each, files: files) else each,
    ];
    _changes.add(_tasks);
  }

  /// [task] with what hand-in adds to it, every other field kept.
  static Task withHandIn(
    Task task, {
    required List<HandedFile>? files,
    int? limit,
    String? run,
    List<Build>? builds,
    String? buildReader,
    String? buildProblem,
  }) => Task(
    name: task.name,
    label: task.label,
    project: task.project,
    securityClass: task.securityClass,
    state: task.state,
    running: task.running,
    helpers: task.helpers,
    agent: task.agent,
    provider: task.provider,
    mode: task.mode,
    prompt: task.prompt,
    branch: task.branch,
    since: task.since,
    activity: task.activity,
    waitingFor: task.waitingFor,
    clearance: task.clearance,
    waiting: task.waiting,
    task: task.task,
    startAction: task.startAction,
    conversation: task.conversation,
    startDetail: task.startDetail,
    phase: task.phase,
    repository: task.repository,
    callerKey: task.callerKey,
    credentials: task.credentials,
    grants: task.grants,
    agentEnded: task.agentEnded,
    run: run ?? task.run,
    handInLimit: limit ?? task.handInLimit,
    files: files,
    builds: builds ?? task.builds,
    buildReader: buildReader ?? task.buildReader,
    buildProblem: buildProblem ?? task.buildProblem,
    workspace: task.workspace,
    place: task.place,
    rights: task.rights,
    readLanded: task.readLanded,
    projectServices: task.projectServices,
  );

  /// Changes what the machine says about [work]'s builds, every other field kept.
  void followBuilds(String work, {List<Build>? builds, String? reader, String? problem}) => publish(<Task>[
    for (final task in _tasks)
      if (task.name == work)
        withHandIn(task, files: task.files, builds: builds, buildReader: reader, buildProblem: problem)
      else
        task,
  ]);

  /// What `Credentials` answers. A scenario sets it to produce a shut store, which is a state no
  /// contrived list of names can express.
  VaultState theStoreIs = VaultState.from(
    said(contract.CredentialsAnswer.fromJson, const <String, dynamic>{
      'vault': '/home/somebody/.local/share/porelo/vault.bin',
      'exists': true,
      'credentials': <Map<String, dynamic>>[
        <String, dynamic>{'name': 'a-provider', 'type': 'api-key', 'characters': 108},
      ],
      'readable': true,
    }),
  );

  /// What the next [lock] answers.
  Locked nextLock = const Locked(keyring: true, wasCached: true, holding: 0);

  /// How long `Credentials` takes to answer, so a slow one can be overtaken by a fast one.
  Duration credentialsTake = Duration.zero;

  /// Every question asked of the store, in the order it was asked.
  final List<String> storeAsked = <String>[];

  /// What reading its store fails with, where set.
  Exception? credentialsFail;

  @override
  Future<VaultState> credentials() async {
    _mustOffer(PoreloFunction.vault, 'Credentials');
    _mustHaveAnswered();
    storeAsked.add('credentials');
    if (credentialsTake > Duration.zero) await Future<void>.delayed(credentialsTake);
    if (credentialsFail case final failure?) throw failure;
    final store = theStoreIs;
    // The records come beside what the store holds, and are read even with it shut.
    return VaultState(
      vault: store.vault,
      exists: store.exists,
      credentials: store.credentials,
      readable: store.readable,
      records: theRecords,
    );
  }

  /// The adapters the machine has: Porelo's own git, and one whose review service takes only a token.
  List<AdapterInfo> theAdapters = const <AdapterInfo>[
    AdapterInfo(
      adapter: 'git',
      builtIn: true,
      services: <AdapterService>[
        AdapterService(
          name: 'git',
          contract: 'Git',
          version: 1,
          functions: <String>['fetch', 'push'],
          credentialKinds: <String>['token', 'ssh-key', 'basic'],
        ),
      ],
    ),
    AdapterInfo(
      adapter: 'github',
      services: <AdapterService>[
        AdapterService(
          name: 'review',
          contract: 'Review',
          version: 2,
          functions: <String>['read', 'open', 'comment'],
          credentialKinds: <String>['token'],
        ),
      ],
      instances: <AdapterInstance>[
        AdapterInstance(service: 'review', address: 'https://github.com/', projects: <String>['a-project']),
      ],
    ),
  ];

  /// Whether the machine is a Porelo older than the adapters listing.
  bool adaptersAreMissing = false;

  @override
  Future<List<AdapterInfo>> adapters() async {
    _mustOffer(PoreloFunction.gate, 'Adapters');
    if (adaptersAreMissing) throw const FeatureNotSupported('Adapters');
    return theAdapters;
  }

  /// The credentials this machine holds.
  List<CredentialRecord> theRecords = <CredentialRecord>[];

  /// Files that exist on the machine, which a credential kept in a file finds.
  Set<String> filesOnTheMachine = <String>{};

  /// Every credential declared, as it was asked.
  final List<AskedDeclaration> declared = <AskedDeclaration>[];

  /// Every id forgotten.
  final List<String> forgottenIds = <String>[];

  /// Every need a credential check was asked about.
  final List<CredentialNeed> checkedNeeds = <CredentialNeed>[];

  /// What the next credential check answers; null answers ready, with the instance the need's address maps to.
  CredentialChecked? nextCheck;

  /// Whether a check is answered only when the scenario says so, and the checks waiting.
  bool holdingChecks = false;
  final List<Completer<void>> heldChecks = <Completer<void>>[];

  /// Acts like Porelo: a record of a value already there is kept at once, a vault entry needs storing first, and
  /// the same id declared again replaces the first.
  @override
  Future<CredentialDeclared> credentialDeclare({
    required String id,
    required CredentialInstance instance,
    CredentialException? exception,
    CredentialHolder holder = CredentialHolder.person,
    String? account,
    required String kind,
    Map<String, String>? parameters,
    String? source,
    String? location,
    String? fromFile,
    bool? dryRun,
  }) async {
    final where = source ?? 'VAULT';
    final asked = (
      id: id,
      instance: instance,
      exception: exception,
      holder: holder,
      account: account,
      kind: kind,
      source: source,
      location: location,
      fromFile: fromFile,
    );
    if (dryRun == true && holdingChecks) {
      final held = Completer<void>();
      heldChecks.add(held);
      await held.future;
    }
    if (dryRun == true) {
      dryRuns.add(asked);
      return _wouldDeclare(asked, where);
    }
    declared.add(asked);
    fromFiles.add(fromFile);
    if (nextDeclare case final fixed?) return fixed;
    final record = _recordOf(asked, where, present: where == 'FILE' && _onTheMachine(location ?? ''));
    final replaced = theRecords.any((each) => each.id == id);
    // A value still to be stored is recorded by the command that stores it, as Porelo does.
    if (where != 'VAULT') {
      theRecords = <CredentialRecord>[
        for (final each in theRecords)
          if (each.id != id) each,
        record,
      ];
    }
    return CredentialDeclared(
      record: record,
      storeCommand: _storeCommand(asked, where),
      storeStdin: where == 'VAULT' && kind == 'ssh-key' && fromFile == null ? 'the private key file' : '',
      replaced: replaced,
      recorded: where != 'VAULT',
      outcome: where == 'VAULT' ? 'MISSING_VALUE' : 'READY',
    );
  }

  CredentialRecord _recordOf(AskedDeclaration asked, String where, {required bool present}) => CredentialRecord(
    id: asked.id,
    instance: asked.instance,
    exception: asked.exception,
    holder: asked.holder,
    account: (asked.account ?? '').isEmpty ? null : CredentialAccount(login: asked.account!),
    kind: asked.kind,
    source: where,
    location: asked.location ?? '',
    protected: where == 'VAULT',
    present: present,
  );

  /// What a dry run asked, in order; nothing of it is recorded.
  final dryRuns = <AskedDeclaration>[];

  /// What the next real declaration answers, in place of what this machine would; it records nothing then.
  CredentialDeclared? nextDeclare;

  /// The `fromFile` of each real declaration, in order.
  final fromFiles = <String?>[];

  /// Variables set on the machine, which a credential kept in one finds.
  Set<String> variablesOnTheMachine = <String>{};

  /// Who the forge says a key logs in as, by its path, as a dry run answers it.
  Map<String, String> identities = <String, String>{};

  /// Whether a file is there: one put there by a scenario, or a key the machine lists.
  bool _onTheMachine(String path) =>
      filesOnTheMachine.contains(path) || (keysOnTheMachine ?? const <SshKey>[]).any((each) => each.path == path);

  List<String> _storeCommand(AskedDeclaration asked, String where) => where != 'VAULT'
      ? const <String>[]
      : <String>[
          'porelo',
          'credentials',
          'declare',
          '--id=${asked.id}',
          '--instance=${asked.instance.adapter}@${asked.instance.where}',
          '--holder=${asked.holder.kind}',
          if ((asked.account ?? '').isNotEmpty) '--account=${asked.account}',
          '--kind=${asked.kind}',
          if (asked.fromFile != null) '--from-file=${asked.fromFile}',
        ];

  /// Answers a dry run as the machine does: the refusals a declaration owes, a value
  /// that is not there, and for a key the forge's greeting — nothing written.
  CredentialDeclared _wouldDeclare(AskedDeclaration asked, String where) {
    final name = asked.location ?? '';
    final present = switch (where) {
      'FILE' => _onTheMachine(name),
      'ENVIRONMENT' => variablesOnTheMachine.contains(name),
      'AGENT' => true,
      _ => false,
    };
    final record = _recordOf(asked, where, present: present);
    final at = asked.instance.where;
    if (!RegExp(r'^[a-z][a-z0-9-]{0,62}$').hasMatch(asked.id)) {
      return CredentialDeclared(record: record, outcome: 'ID_INVALID', detail: 'that id is not one Porelo takes');
    }
    // As the daemon refuses a kind: no service of the instance's adapter takes it, git at a forge's git addresses too.
    final adapter = theAdapters.where((each) => each.adapter == asked.instance.adapter).firstOrNull;
    final serves = <AdapterService>[
      ...?adapter?.services,
      if (adapter != null && adapter.gitAddresses.isNotEmpty)
        ...?theAdapters.where((each) => each.builtIn).firstOrNull?.services,
    ];
    if (serves.isNotEmpty && !serves.any((each) => each.credentialKinds.contains(asked.kind))) {
      return CredentialDeclared(
        record: record,
        outcome: 'KIND_REFUSED',
        detail: "no service of ${asked.instance.adapter} at '$at' takes ${asked.kind}",
      );
    }
    if (where == 'VAULT' && !theStoreIs.exists) {
      return CredentialDeclared(
        record: record,
        storeCommand: _storeCommand(asked, where),
        outcome: 'NO_VAULT',
        detail: "this account has no vault yet, so there is nowhere to put '${asked.id}'",
      );
    }
    if (where == 'VAULT' && !theStoreIs.readable) {
      return CredentialDeclared(
        record: record,
        storeCommand: _storeCommand(asked, where),
        outcome: 'VAULT_LOCKED',
        detail: 'the vault is shut, so nothing can be put in it',
      );
    }
    return CredentialDeclared(
      record: record,
      storeCommand: _storeCommand(asked, where),
      outcome: where != 'VAULT' && present ? 'READY' : 'MISSING_VALUE',
      identity: where == 'FILE' ? identities[name] ?? '' : '',
      detail: present ? 'it would be used for $at' : 'nothing holds its value yet',
    );
  }

  @override
  Future<CredentialForgotten> credentialForget(String id) async {
    forgottenIds.add(id);
    final gone = theRecords.where((each) => each.id == id).firstOrNull;
    theRecords = <CredentialRecord>[
      for (final each in theRecords)
        if (each.id != id) each,
    ];
    return CredentialForgotten(
      forgotten: gone != null,
      leftBehind: gone == null || gone.source == 'AGENT'
          ? ''
          : gone.source == 'VAULT'
          ? 'the vault entry credential/$id'
          : 'the ${gone.source.toLowerCase()} ${gone.location}',
    );
  }

  /// Whether the machine is a Porelo older than the check.
  bool checkIsMissing = false;

  /// A host whose remembered key no longer matches, so a follow is refused as a possible interception.
  String? changedHost;

  /// The keys of each host this machine trusts, by host, as a person confirmed them.
  final trustedHostKeys = <String, List<String>>{};

  /// What each host offers right now; a fingerprint not offered is refused, as the machine does.
  Map<String, List<HostKey>> hostsOffer = <String, List<HostKey>>{};

  @override
  Future<HostKeyTrusted> trustHostKey(String host, String fingerprint) async {
    final offered = (hostsOffer[host] ?? const <HostKey>[]).where((each) => each.fingerprint == fingerprint);
    if (offered.isEmpty) {
      return HostKeyTrusted(detail: '$host offers no key with that fingerprint right now. Nothing was recorded.');
    }
    trustedHostKeys.putIfAbsent(host, () => <String>[]).add(fingerprint);
    return HostKeyTrusted(recorded: true, type: offered.first.type, fingerprint: fingerprint);
  }

  /// Each allowance asked for, as the repository and the hash it named.
  final settingsAllowedAsked = <(String, String)>[];

  /// What the machine answers an allowance: `ALLOWED`, or `CHANGED` for a file that moved since it was shown.
  String allowSettingsAnswers = 'ALLOWED';

  @override
  Future<SettingsAllowed> allowSettings(String repository, String hash) async {
    settingsAllowedAsked.add((repository, hash));
    return SettingsAllowed(outcome: allowSettingsAnswers);
  }

  /// The keys the machine's account has; null answers as a Porelo older than the method.
  List<SshKey>? keysOnTheMachine = const <SshKey>[];

  @override
  Future<List<SshKey>> sshKeys() async {
    final keys = keysOnTheMachine;
    if (keys == null) throw const FeatureNotSupported('SshKeys');
    return keys;
  }

  @override
  Future<CredentialChecked> credentialCheck(CredentialNeed need) async {
    if (checkIsMissing) throw const FeatureNotSupported('CredentialCheck');
    checkedNeeds.add(need);
    if (nextCheck case final fixed?) return fixed;
    // The records this machine holds that answer the need, as Porelo picks among them; with none, a need is READY.
    final where = (need.address.isEmpty ? need.instance.where : need.address).toLowerCase();
    final answering = theRecords
        .where(
          (each) =>
              each.holder.kind == need.holder.kind &&
              (need.kind.isEmpty || each.kind == need.kind) &&
              where.startsWith(each.instance.where.toLowerCase()),
        )
        .toList();
    if (answering.length > 1) {
      return CredentialChecked(outcome: 'COLLIDES', collidesWith: [for (final each in answering) each.id]);
    }
    if (answering.length == 1) {
      final one = answering.single;
      return CredentialChecked(outcome: one.present ? 'READY' : 'MISSING_VALUE', record: one, instance: one.instance);
    }
    return CredentialChecked(
      outcome: 'READY',
      instance: need.address.isEmpty ? need.instance : _instanceOf(need.address),
    );
  }

  /// The instance a repository's address belongs to: Porelo's own git at its host.
  static CredentialInstance? _instanceOf(String address) {
    final scp = RegExp(r'^[^@/]+@([^:/]+):').firstMatch(address);
    final host = scp?.group(1) ?? Uri.tryParse(address)?.host ?? '';
    return host.isEmpty ? null : CredentialInstance(adapter: 'git', address: 'https://$host/');
  }

  @override
  Future<Locked> lock() async {
    storeAsked.add('lock');
    // Shutting really shuts it, so the button beside the stop turns into the one that opens it.
    if (theStoreIs.readable) {
      _whileOpen = theStoreIs;
      theStoreIs = VaultState.from(
        said(contract.CredentialsAnswer.fromJson, <String, dynamic>{
          'vault': theStoreIs.vault,
          'exists': true,
          'credentials': <Map<String, dynamic>>[],
          'readable': false,
        }),
      );
    }
    return nextLock;
  }

  /// What the store held before it was shut, for a device to open it onto again.
  VaultState? _whileOpen;

  /// What the next [canStart] answers. A scenario sets it to produce a locked vault or a missing
  /// credential, neither of which a contrived agent list can produce.
  Readiness? nextReadiness;

  /// What [canStart] answers for one agent, before [nextReadiness]: a vault holds what each agent
  /// signs in with on its own.
  final Map<String, Readiness> readinessOf = <String, Readiness>{};

  /// How often whether work can start was asked.
  int canStartAsked = 0;

  /// Runs while the machine is asked whether work can start, before it answers.
  Future<void> Function()? whileAskedToStart;

  /// What the machine says when it fails to answer whether work can start; null while it answers.
  String? canStartFails;

  /// The vault's keyslots, as Porelo's proposal has them: the recovery passphrase, and every device
  /// enrolled here. Behaves like the node — a share it has seen opens its slot, nothing else does —
  /// so a screen that ignored an answer would fail a scenario rather than pass one.
  final List<({Keyslot slot, String share})> keyslotsHeld = <({Keyslot slot, String share})>[
    (
      slot: const Keyslot(
        id: 'slot-0',
        name: 'recovery passphrase',
        storage: KeyslotStorage(''),
        enrolled: '2026-09-01T10:00:00Z',
        lastUsed: '',
        self: false,
        recovery: true,
      ),
      share: '',
    ),
  ];

  /// Every share that was sent here, to check nothing was sent twice or kept.
  final List<String> sharesSent = <String>[];

  /// How long each unlock asked for, null where it asked for no bound.
  final List<int?> unlocksFor = <int?>[];

  /// Set for a Porelo from before keyslots, which does not know the four methods.
  bool keyslotsUnknown = false;

  /// What the next enrollment answers instead of enrolling, as a node with a reason of its own.
  KeyslotOutcome? enrollingAnswers;

  /// Set to lose the connection while an enrollment is on its way.
  bool enrollingLosesTheConnection = false;

  void _b60(String method) {
    if (keyslotsUnknown) throw FeatureNotSupported(method);
  }

  @override
  Future<Enrolled> enrollDevice({required String name, required String share, required KeyslotStorage storage}) async {
    _b60('EnrollDevice');
    sharesSent.add(share);
    if (enrollingLosesTheConnection) throw const Disconnected('the forward went away');
    if (enrollingAnswers case final outcome?) {
      return Enrolled(outcome: outcome, slot: null, detail: '');
    }
    if (!storage.recognized) {
      return const Enrolled(outcome: KeyslotOutcome.unknownStorage, slot: null, detail: '');
    }
    final known = keyslotsHeld.where((held) => held.share == share).firstOrNull;
    if (known != null) {
      return Enrolled(outcome: KeyslotOutcome.alreadyEnrolled, slot: known.slot, detail: '');
    }
    final slot = Keyslot(
      id: 'slot-${keyslotsHeld.length}',
      name: name,
      storage: storage,
      enrolled: '2026-09-18T08:00:00Z',
      lastUsed: '',
      self: false,
      recovery: false,
    );
    keyslotsHeld.add((slot: slot, share: share));
    return Enrolled(outcome: KeyslotOutcome.enrolled, slot: slot, detail: '');
  }

  @override
  Future<List<Keyslot>> keyslots() async {
    _mustOffer(PoreloFunction.vault, 'Keyslots');
    _b60('Keyslots');
    return <Keyslot>[for (final held in keyslotsHeld) held.slot];
  }

  @override
  Future<Revoked> revokeKeyslot(String id) async {
    _b60('RevokeKeyslot');
    final before = keyslotsHeld.length;
    keyslotsHeld.removeWhere((held) => held.slot.id == id);
    return Revoked(
      outcome: keyslotsHeld.length == before ? KeyslotOutcome.noSuchSlot : KeyslotOutcome.revoked,
      remaining: <Keyslot>[for (final held in keyslotsHeld) held.slot],
      detail: '',
    );
  }

  @override
  Future<UnlockedWithShare> unlockWithShare({required String share, int? minutes}) async {
    _b60('UnlockWithShare');
    sharesSent.add(share);
    unlocksFor.add(minutes);
    final opens = keyslotsHeld.where((held) => held.share.isNotEmpty && held.share == share).firstOrNull;
    if (opens == null) {
      return const UnlockedWithShare(outcome: KeyslotOutcome.shareRejected, until: '', slot: null, detail: '');
    }
    theStoreIs = _whileOpen ?? theStoreIs;
    return UnlockedWithShare(
      outcome: KeyslotOutcome.unlocked,
      until: '2026-09-18T08:30:00Z',
      slot: opens.slot,
      detail: '',
    );
  }

  /// A name this machine refuses, and its words, the way a daemon with a rule of its own would.
  ({String name, String words})? refusedName;

  /// Refuses anything but the name of a project this machine has, as Porelo does since projects are
  /// named rather than pointed at. Loud rather than a refusal a screen could render: a path sent
  /// here is this interface being wrong, never the machine answering.
  void mustBeAProject(String project) {
    if (!theProjectsItHas.any((each) => each.name == project)) {
      throw StateError('"$project" is not the name of a project this machine has');
    }
  }

  /// Every name `CanStart` was asked about, null where none was sent.
  final List<String?> askedAboutNames = <String?>[];

  /// What each repository adds to what the project may reach, by repository name.
  final Map<String, List<EgressHost>> theRepositoryAdds = <String, List<EgressHost>>{};

  /// Every repository `Egress` was asked about, null where none was sent.
  final List<String?> egressAskedIn = <String?>[];

  /// Every repository `SetEgress` was asked to write into, null where none was sent.
  final List<String?> egressChangedIn = <String?>[];

  /// The entry nobody has granted yet, which `CanStart` answers `AUTHORIZATION_NEEDED` for, or null.
  String? grantNeededFor;

  /// How many more times `CanStart` answers that the agent asked for is not installed, naming no
  /// agent, while `Agents` lists it: as `vm` answered once.
  int refusesTheAgent = 0;

  /// Every set of credentials `CanStart` was asked about, empty where none was sent.
  final List<Map<String, String>> askedAboutCredentials = <Map<String, String>>[];

  /// The destinations and providers a credential can be for here, as the machine checks them.
  Set<String> get declaredPlaces => <String>{
    for (final each in destinationsHere)
      if (each.inForce) each.name,
    for (final each in theProvidersItHas.providers) each.name,
  };

  /// Every repository `CanStart` was asked about, null where none was sent.
  final List<String?> askedAboutRepositories = <String?>[];

  /// The forges, branches and subtrees this machine reaches.
  @override
  final FakeSources sources = FakeSources();

  /// What `CanStart` was asked of several repositories, null for each question about one.
  final List<({List<ChosenSource> sources, NewCheckout checkout})?> askedAboutSources =
      <({List<ChosenSource> sources, NewCheckout checkout})?>[];

  /// What each start named of several repositories, null for a start in one.
  final List<({List<ChosenSource> sources, NewCheckout checkout})?> startedSources =
      <({List<ChosenSource> sources, NewCheckout checkout})?>[];

  /// What the machine finds of a source, by its directory; ready where none is named.
  final Map<String, SourceOutcome> sourceOutcomes = <String, SourceOutcome>{};

  /// The directories whose push could not be asked for.
  final Set<String> pushNotAsked = <String>{};

  /// Why a new checkout is refused where it was asked for, as the wire's word; null while it is not.
  String? checkoutRefusedAs;

  /// The names the machine refuses for a new checkout as taken, by the folder asked for; '' for its own place.
  final Map<String, Set<String>> checkoutsTaken = <String, Set<String>>{};

  /// What the machine says of that refusal beside its word.
  String checkoutRefusedWhy = '';

  /// Checks only so many of the sources, as a machine that misreads the question; null for all.
  int? checksOnly;

  /// What `CanStart` throws in place of an answer; null while it answers.
  Object? readinessFails;

  /// Holds each `CanStart` asked while it is set, until the test completes it.
  Completer<void>? heldReadiness;

  @override
  Future<Readiness> canStart({
    String? project,
    String? agent,
    String? task,
    String? repository,
    Map<String, String>? credentials,
    List<ChosenSource>? sources,
    NewCheckout? newCheckout,
    bool noGate = false,
  }) async {
    if ((sources == null) != (newCheckout == null)) throw StateError('sources and their checkout go together');
    if (sources != null && repository != null) throw StateError('one repository beside several');
    _onlyOneOf(noGate, repository);
    askedNoGate.add(noGate);
    askedAboutSources.add(sources == null ? null : (sources: sources, checkout: newCheckout!));
    await heldReadiness?.future;
    if (readinessFails case final failure?) throw failure;
    final answer = await _canStartInOne(
      project: project,
      agent: agent,
      task: task,
      repository: repository,
      credentials: credentials,
      inANewCheckout: sources != null,
      noGate: noGate,
    );
    if (!answer.ready) return answer;
    if (sources == null) return _withTheSubtreesOf(repository, answer);
    final checks = <SourceCheck>[
      for (final source in sources.take(checksOnly ?? sources.length))
        SourceCheck(
          directory: source.takes,
          address: source.address,
          branch: source.branch,
          outcome: sourceOutcomes[source.takes] ?? SourceOutcome.ready,
          pushChecked: !pushNotAsked.contains(source.takes),
          detail: 'said of ${source.takes}',
        ),
    ];
    final taken = checkoutsTaken[newCheckout!.folder ?? '']?.contains(newCheckout.name) ?? false;
    final refusedAs = taken ? 'NAME_TAKEN' : checkoutRefusedAs;
    final ready = refusedAs == null && checks.every((each) => each.ready);
    return Readiness(
      ready: ready,
      outcome: ready
          ? StartOutcome.ready
          : refusedAs == null
          ? StartOutcome.sourcesRefused
          : StartOutcome.checkoutRefused,
      agent: answer.agent,
      provider: answer.provider,
      credential: answer.credential,
      detail: ready
          ? ''
          : refusedAs == null
          ? 'the machine refuses it'
          : checkoutRefusedWhy,
      agentSource: answer.agentSource,
      sources: checks,
      checkoutReason: refusedAs ?? '',
    );
  }

  /// [answer] with a check for each subtree of [repository]'s checkout and each submodule beside one, as Porelo answers
  /// it: refused unless every one is ready.
  Readiness _withTheSubtreesOf(String? repository, Readiness answer) {
    final held = sources.checkouts[repository];
    if (held == null || held.subtrees.isEmpty) return answer;
    SourceCheck check(String directory, SourceOutcome found, {String? address, String? branch}) => SourceCheck(
      directory: directory,
      address: address,
      branch: branch,
      outcome: sourceOutcomes[directory] ?? found,
      pushChecked: !pushNotAsked.contains(directory),
      detail: 'said of $directory',
    );
    final checks = <SourceCheck>[
      for (final each in held.subtrees)
        if (!subtreesNotChecked.contains(each.directory))
          check(
            each.directory,
            !each.squashed
                ? SourceOutcome.notSquashed
                : each.address == null
                ? SourceOutcome.addressUnknown
                : const <String>{'kept', 'made'}.contains(each.addressFrom)
                ? SourceOutcome.ready
                : SourceOutcome.addressUnconfirmed,
            address: each.address,
            branch: each.branch,
          ),
      for (final each in held.submodules) check(each, SourceOutcome.submodule),
      for (final each in sourceOutcomes.keys)
        if (!held.submodules.contains(each) && held.subtrees.every((subtree) => subtree.directory != each))
          check(each, sourceOutcomes[each]!),
    ];
    final ready = checks.every((each) => each.ready);
    return Readiness(
      ready: ready,
      outcome: ready ? StartOutcome.ready : StartOutcome.sourcesRefused,
      agent: answer.agent,
      provider: answer.provider,
      credential: answer.credential,
      detail: ready ? '' : 'the machine refuses a subtree',
      agentSource: answer.agentSource,
      sources: checks,
    );
  }

  /// The subtrees `CanStart` leaves without a check, as a machine that misreads the question.
  final Set<String> subtreesNotChecked = <String>{};

  Future<Readiness> _canStartInOne({
    String? project,
    String? agent,
    String? task,
    String? repository,
    Map<String, String>? credentials,
    bool inANewCheckout = false,
    bool noGate = false,
  }) async {
    canStartAsked++;
    await whileAskedToStart?.call();
    askedAboutCredentials.add(credentials ?? const <String, String>{});
    final failing = canStartFails;
    if (failing != null) throw DaemonRefusal('Failed', <String, dynamic>{'message': failing});
    if (project != null && !(inANewCheckout && project == defaultProject)) mustBeAProject(project);
    askedAboutNames.add(task);
    askedAboutRepositories.add(repository);
    if (refusesTheAgent > 0 && agent != null) {
      refusesTheAgent--;
      return Readiness(
        ready: false,
        outcome: StartOutcome('UNKNOWN_AGENT'),
        agent: '',
        provider: '',
        credential: '',
        detail: "No agent named '$agent' is installed. Found: none",
      );
    }
    // As a Porelo with repositories per project answers: a project that names repositories needs one chosen.
    final named = theProjectsItHas.where((each) => each.name == project).firstOrNull?.repositories;
    if (!inANewCheckout && !noGate && repository == null && named != null && named.isNotEmpty) {
      return Readiness(
        ready: false,
        outcome: StartOutcome.noRepositoryChosen,
        agent: agent ?? '',
        provider: '',
        credential: '',
        detail: 'choose one of: ${named.join(', ')}',
      );
    }
    final ungranted = grantNeededFor;
    if (ungranted != null) {
      return Readiness(
        ready: false,
        outcome: StartOutcome.authorizationNeeded,
        agent: agent ?? '',
        provider: '',
        credential: ungranted,
        detail: 'porelo vault authorize $ungranted',
      );
    }
    // As Porelo answers it: a credential for a destination nobody declared refuses every mode.
    for (final given in (credentials ?? const <String, String>{}).entries) {
      if (!declaredPlaces.contains(given.value)) {
        return Readiness(
          ready: false,
          outcome: StartOutcome.unknownDestination,
          agent: agent ?? '',
          provider: '',
          credential: given.key,
          detail:
              "the run names credential '${given.key}' for '${given.value}', and no destination or "
              'provider of that name is declared here',
        );
      }
    }
    final refused = refusedName;
    if (refused != null && task == refused.name) {
      return Readiness(
        ready: false,
        outcome: StartOutcome.badTaskName,
        agent: agent ?? '',
        provider: '',
        credential: '',
        detail: refused.words,
      );
    }
    final ofTheAgent = agent == null ? null : readinessOf[agent];
    if (ofTheAgent != null) return ofTheAgent;
    return nextReadiness ??
        const Readiness(
          ready: true,
          outcome: StartOutcome.ready,
          agent: 'an-agent',
          provider: 'a-provider',
          credential: 'a-provider',
          detail: '',
          agentSource: 'ONLY_ONE',
        );
  }

  /// Set to lose the machine part way through stopping it.
  bool refusePanic = false;

  /// What backups a project has. Set by the scenario.
  ///
  /// **One that was moved is in here on purpose**: a record is not the bundle, and an absent file
  /// is shown rather than dropped — dropping it would say the backup was never taken.
  List<Backup> theBackupsItHas = <Backup>[
    const Backup(
      taken: '2026-09-08T09:15:00Z',
      bundle: '/srv/checkout/backups/before-sync.bundle',
      refs: 2,
      present: true,
      bytes: 4 * 1024 * 1024,
    ),
    const Backup(
      taken: '2026-09-07T18:02:00Z',
      bundle: '/srv/checkout/backups/moved-away.bundle',
      refs: 5,
      present: false,
      bytes: 0,
    ),
  ];

  @override
  Future<List<Backup>> backups(String project, {String? repository}) async {
    _mustOffer(PoreloFunction.projects, 'Backups');
    await _answering();
    backupsAskedIn.add(repository);
    return theBackupsItHas;
  }

  /// Every repository the backups were asked for, null where none was sent.
  final List<String?> backupsAskedIn = <String?>[];

  /// Every repository a sync was asked for, null where none was sent.
  final List<String?> syncedIn = <String?>[];

  /// Every repository a restore was asked to write into, null where none was sent.
  final List<String?> restoredIn = <String?>[];

  /// What a task holds. Set by the scenario.
  ///
  /// **Readable with two zeros by default**, which is *holds nothing* — a scenario that wants
  /// *nobody could look* says so, because those are the two the screen must not merge.
  HeldWork theWorkItHolds = const HeldWork(readable: true, changedFiles: 0, unpushedCommits: 0);

  /// Whether the next ask is for a name that is no task at all.
  bool workHeldIsNoSuchTask = false;

  /// Every task asked about.
  final List<String> held = <String>[];

  @override
  Future<HeldWork> workHeld(String task) async {
    _mustOffer(PoreloFunction.taskCare, 'WorkHeld');
    held.add(task);
    // A wrong name is a refusal, never an unreadable answer: collapsing them would make a
    // client's mistake arrive as a legitimate reading.
    if (workHeldIsNoSuchTask) {
      throw const DaemonRefusal('NoSuchTask');
    }
    return theWorkItHolds;
  }

  /// What the next first start answers. Set by the scenario.
  FirstStart theFirstStartSays = const FirstStart(outcome: 'NOTHING_RECOGNIZED');

  /// What a yes to a first start fails with, in place of an answer. Set by the scenario.
  Object? confirmFails;

  /// Every checkout asked about.
  final List<String> firstStartsAsked = <String>[];

  /// Every yes: the checkout and the hash.
  final List<(String, String)> firstStartsConfirmed = <(String, String)>[];

  @override
  Future<FirstStart> firstStart(String checkout) async {
    firstStartsAsked.add(checkout);
    return theFirstStartSays;
  }

  @override
  Future<String> confirmFirstStart(String checkout, String hash) async {
    if (confirmFails case final failure?) throw failure;
    firstStartsConfirmed.add((checkout, hash));
    return theFirstStartSays.project;
  }

  /// What every task's image was built with. Set by the scenario.
  ImageSettings theImageSays = const ImageSettings(known: false);

  /// What asking for an image's settings fails with, in place of an answer. Set by the scenario.
  Object? imageSettingsFails;

  /// Every task whose image was asked about.
  final List<String> imagesAsked = <String>[];

  @override
  Future<ImageSettings> imageSettings(String task) async {
    imagesAsked.add(task);
    if (imageSettingsFails case final failure?) throw failure;
    return theImageSays;
  }

  /// What the next sync answers. Set by the scenario.
  Synced theSyncAnswers = const Synced(outcome: 'MEASURED', behind: 3, measured: true, reason: 'MEASURED', detail: '');

  /// Every project a sync was asked for.
  final List<String> syncs = <String>[];

  @override
  Future<Synced> syncUpstream(String project, {String? repository}) async {
    syncs.add(project);
    syncedIn.add(repository);
    return theSyncAnswers;
  }

  /// Every task a refresh from its source was asked for.
  final List<String> taskRefreshes = <String>[];

  /// What the next refresh of a task answers. Set by the scenario.
  TaskRefreshed taskRefreshAnswers = const TaskRefreshed(outcome: 'UNCHANGED');

  @override
  Future<TaskRefreshed> refreshTask(String task) async {
    taskRefreshes.add(task);
    return taskRefreshAnswers;
  }

  /// Refs a restore would destroy, or empty when it would destroy none. Set by the scenario.
  List<String> theRestoreWouldDestroy = const <String>[];

  /// Every restore asked for.
  final List<({String bundle, bool preview, bool force})> restores = <({String bundle, bool preview, bool force})>[];

  @override
  Future<Restored> restoreBackup(String project, String bundle, {bool? dryRun, bool? force, String? repository}) async {
    restoredIn.add(repository);
    restores.add((bundle: bundle, preview: dryRun == true, force: force == true));
    final refused = theRestoreWouldDestroy.isNotEmpty && force != true;
    return Restored(
      outcome: dryRun == true
          ? 'PREVIEWED'
          : refused
          ? 'HOLDS_WORK'
          : 'RESTORED',
      mirror: '/srv/$project/.porelo/mirror',
      // Filled under force too: it is what force destroyed, and somebody who forced needs it
      // afterwards rather than only in the warning they clicked past.
      unreviewed: theRestoreWouldDestroy,
      detail: '',
    );
  }

  /// Whether the next deletion finds the file there. Set by the scenario.
  bool theBundleIsThere = true;

  /// Every backup deletion asked for.
  final List<({String bundle, bool preview})> backupDeletions = <({String bundle, bool preview})>[];

  @override
  Future<BackupDeleted> deleteBackup(String project, String bundle, {bool? dryRun}) async {
    backupDeletions.add((bundle: bundle, preview: dryRun == true));
    final known = theBackupsItHas.where((each) => each.bundle == bundle);
    if (known.isEmpty) {
      return const BackupDeleted(
        outcome: 'NO_SUCH_BACKUP',
        fileRemoved: false,
        refs: 0,
        detail: 'no record names that path',
      );
    }
    return BackupDeleted(
      outcome: dryRun == true ? 'PREVIEWED' : 'DELETED',
      fileRemoved: theBundleIsThere,
      refs: known.first.refs,
      detail: '',
    );
  }

  /// What the next creation answers. Set by the scenario.
  ///
  /// **The rendered file is filled even on a refusal**, because seeing what was rejected is most
  /// of understanding why.
  String theCreationAnswers = 'CREATED';

  /// Set for a Porelo too old to choose where a project file goes, which a current daemon
  /// does.
  bool choosesNoPlace = false;

  /// Every creation asked for.
  final List<({String file, String name, String securityClass, bool preview})> creations =
      <({String file, String name, String securityClass, bool preview})>[];

  /// What a build prints before it ends. Set by the scenario.
  List<String> theBuildPrints = <String>[
    'STEP 1/6: FROM ubuntu:24.04',
    'STEP 4/6: RUN apt-get install -y git',
    'COMMIT porelo/checkout:latest',
  ];

  /// How the next build ends.
  String theBuildEndsWith = 'PREPARED';

  /// Every build asked for: the project, the depth, and whether it was a preview.
  final List<({String project, String? rebuild, bool preview})> builds =
      <({String project, String? rebuild, bool preview})>[];

  @override
  Stream<PrepareProgress> prepare(String project, {String? agent, String? rebuild, bool? dryRun}) async* {
    mustBeAProject(project);
    builds.add((project: project, rebuild: rebuild, preview: dryRun == true));
    for (final line in theBuildPrints) {
      yield PrepareProgress(line: line);
    }
    yield PrepareProgress(
      outcome: theBuildEndsWith,
      image: theBuildEndsWith == 'PREPARED' ? 'porelo/checkout:latest' : '',
      // Read back rather than echoed: a depth the daemon did not recognize has to be visible.
      rebuild: rebuild ?? 'CACHED',
      detail: theBuildEndsWith == 'FAILED' ? 'STEP 4/6: RUN apt-get install -y git returned 100' : '',
    );
  }

  /// What the machine answers about itself. Set by the scenario.
  ///
  /// **Ready with nothing wrong by default**, because that is the ordinary machine — a scenario
  /// that wants a broken one says which probe broke.
  Health theHealthItReports = const Health(
    probes: <Probe>[
      Probe(name: 'podman', state: 'OK', detail: '5.2.1', action: ''),
      Probe(name: 'nft', state: 'OK', detail: 'v1.0.9', action: ''),
    ],
    ready: true,
  );

  /// Every time the machine was asked whether it can run anything.
  int healthAsked = 0;

  /// Set for a daemon older than `Doctor`.
  bool doctorIsUnsupported = false;

  @override
  Future<Health> doctor() async {
    _mustOffer(PoreloFunction.machine, 'Doctor');
    healthAsked++;
    if (doctorIsUnsupported) {
      throw const FeatureNotSupported('Doctor');
    }
    return theHealthItReports;
  }

  /// What the machine says is installed. Set by the scenario; a refusal to throw where [installationRefused] is set.
  Installation theInstallationItReports = const Installation(
    kind: InstallationKind.minimal,
    features: <Feature>[
      Feature(name: 'matrix', state: FeatureState.absent),
      Feature(name: 'forge', state: FeatureState.absent),
      Feature(name: 'kvm', state: FeatureState.absent),
      Feature(name: 'vm-pool', state: FeatureState.absent),
      Feature(name: 'filter', state: FeatureState.absent),
    ],
  );

  /// Why the machine refuses to say what is installed, where it refuses.
  Object? installationRefused;

  /// Every time the machine was asked what is installed.
  int installationAsked = 0;

  @override
  Future<Installation> installation() async {
    _mustOffer(PoreloFunction.machine, 'Installation');
    installationAsked++;
    if (installationRefused case final refusal?) throw refusal;
    return theInstallationItReports;
  }

  /// What providers the machine has. Set by the scenario.
  Providers theProvidersItHas = const Providers(
    providers: <Provider>[
      Provider(
        name: 'a-provider',
        label: 'A Provider',
        upstream: 'api.example.test',
        dialects: <String>['api-key'],
        authenticated: true,
        credentialType: 'api-key',
        credentialName: 'a-provider',
        storeCommand: 'porelo vault put a-provider',
      ),
      // Not authenticated, and stored under the *agent's* name rather than its own — the fallback
      // key a client could never have worked out.
      Provider(
        name: 'other-provider',
        label: 'Another Provider',
        upstream: 'api.other.test',
        dialects: <String>['api-key', 'oauth'],
        authenticated: false,
        credentialType: '',
        credentialName: 'an-agent',
        storeCommand: 'porelo vault put an-agent --type oauth',
      ),
    ],
    readable: true,
  );

  @override
  Future<Providers> providers() async {
    _mustOffer(PoreloFunction.agents, 'Providers');
    if (providersRefused) throw const DaemonRefusal('Failed');
    return theProvidersItHas;
  }

  /// Whether `Providers` is refused. Set by the scenario.
  bool providersRefused = false;

  /// What the next import answers. Set by the scenario.
  Imported theImportAnswers = const Imported(
    outcome: 'IMPORTED',
    name: 'an-agent',
    type: 'api-key',
    length: 51,
    source: '/home/somebody/.config/an-agent/credentials.json',
    detail: '',
  );

  /// Which agents were asked to be imported.
  final List<String?> imports = <String?>[];

  /// Whether the next import is refused. Set by the scenario.
  bool importRefused = false;

  @override
  Future<Imported> importCredential({String? agent, String? configDirectory}) async {
    imports.add(agent);
    if (importRefused) throw const DaemonRefusal('Failed');
    // Stored, the machine reads the agent signed in from then on.
    if (theImportAnswers.stored && agent != null && signInOf.containsKey(agent)) {
      signInOf[agent] = AgentSignIn(agent: agent, state: 'SIGNED_IN');
    }
    return theImportAnswers;
  }

  /// Which node this backend is. Set by the scenario; empty means a daemon that cannot say.
  ///
  /// **Two different ones by default**, because that is the ordinary case — one machine per node.
  /// A scenario that wants the same node says so, and one that wants a daemon too old to answer
  /// clears it.
  String nodeId = 'node-a';

  @override
  Future<String> node() async {
    _mustOffer(PoreloFunction.machine, 'Node');
    return nodeId;
  }

  /// The limits line this machine gives; null for one that does not answer the call. All four at 1.0 by default.
  String? givenLimits = '';

  @override
  Future<String> limitsLine() async {
    _mustOffer(PoreloFunction.machine, 'Limits');
    final line = givenLimits;
    if (line == null) throw const FeatureNotSupported('Limits');
    return line;
  }

  /// The account settings this machine gives; null for one that does not answer the call.
  AccountSettings? givenSettings = const AccountSettings(
    certificateDays: 7,
    cardDays: 30,
    renewNoticeDays: 7,
    askedAboutDays: 7,
    keptDays: 30,
  );

  @override
  Future<AccountSettings> accountSettings() async {
    _mustOffer(PoreloFunction.machine, 'AccountSettings');
    return givenSettings ?? (throw const FeatureNotSupported('AccountSettings'));
  }

  /// What the next deletion answers. Set by the scenario.
  DeleteOutcome deletionAnswers = DeleteOutcome.deleted;

  /// Every deletion asked for: the project, and whether it was a preview and whether it was
  /// forced. **Read off the socket** — a screen that shows a preview while having removed a
  /// project is exactly the failure this guards.
  final List<({String project, bool preview, bool force})> deletions = <({String project, bool preview, bool force})>[];

  /// Set to refuse the next [removeProject] the way the daemon refuses one.
  DaemonRefusal? refuseToRemove;

  /// What `Clear` was asked, in order.
  final List<({String? project, bool dryRun, bool force})> clears = <({String? project, bool dryRun, bool force})>[];

  /// Whether `Clear` stops before removing anything, as with unreviewed work, until forced.
  bool clearRefusesUnforced = false;

  @override
  Future<Cleared> clear({String? project, bool? dryRun, bool? force}) async {
    clears.add((project: project, dryRun: dryRun == true, force: force == true));
    final refused = clearRefusesUnforced && force != true;
    final status = dryRun == true || refused ? 'WOULD_REMOVE' : 'REMOVED';
    final there = await tasks();
    final projects = <String>[
      for (final each in theProjectsItHas)
        if (project == null || each.name == project) each.name,
    ];
    final cleared = Cleared(
      // A dry run refuses as the clearing would, and still lists what force takes.
      refused: refused,
      items: <ClearedItem>[
        for (final name in projects) ...<ClearedItem>[
          if (refused && there.any((task) => task.project == name && (task.waiting > 0 || task.running)))
            ClearedItem(
              kind: 'project',
              what: name,
              status: 'NOT_REMOVED',
              why: there.any((task) => task.project == name && task.waiting > 0)
                  ? '1 push(es) reached the gate and nobody reviewed them. Nothing else has them: review or reject '
                        'them, or say force.; nothing was removed - clear it with --force to remove that too'
                  : '1 task(s) are still up. Stop them, or say force.; nothing was removed - clear it with --force to '
                        'remove that too',
            ),
          ClearedItem(kind: 'MIRROR', what: '/srv/$name/.porelo/mirror', status: status),
          if (theProjectsItHas.any((each) => each.name == name && each.prepared))
            ClearedItem(kind: 'IMAGE', what: 'porelo/$name', status: status),
          ClearedItem(kind: 'REGISTRY', what: '/home/alice/.config/porelo/projects/$name', status: status),
          for (final task in there)
            if (task.project == name) ClearedItem(kind: 'TASK', what: task.name, status: status),
        ],
        if (project == null)
          ClearedItem(
            kind: 'transport',
            what: 'what the matrix transport and this machine keep for this account',
            status: status,
          ),
        for (final key in deployKeysMade)
          ClearedItem(
            kind: 'deploy key',
            what: key.title,
            status: 'FOR_A_PERSON',
            why: 'removed with your forge sign-in',
          ),
      ],
      keys: List<MachineDeployKey>.of(deployKeysMade),
      signer: theMessageKey.line,
    );
    if (dryRun != true && !cleared.refused) {
      theProjectsItHas = <Project>[
        for (final each in theProjectsItHas)
          if (!projects.contains(each.name)) each,
      ];
    }
    return cleared;
  }

  @override
  Future<Deletion> removeProject(String project, {bool? dryRun, bool? force}) async {
    final refusal = refuseToRemove;
    if (refusal != null) throw refusal;
    deletions.add((project: project, preview: dryRun == true, force: force == true));
    final refused = deletionAnswers.canBeForced && force != true;
    // A project removed is no longer listed, as Porelo lists it.
    if (dryRun != true && !refused) {
      theProjectsItHas = [
        for (final each in theProjectsItHas)
          if (each.name != project) each,
      ];
    }
    return Deletion(
      outcome: dryRun == true
          ? DeleteOutcome.previewed
          : refused
          ? deletionAnswers
          : DeleteOutcome.deleted,
      // Filled for a refusal too, so the cost can be shown beside the reason it was stopped.
      removes: const <Removal>[
        Removal(kind: 'MIRROR', what: '/srv/checkout/.porelo/mirror'),
        Removal(kind: 'IMAGE', what: 'porelo/checkout:latest'),
        Removal(kind: 'TASK', what: 'porelo-checkout-shell'),
        Removal(kind: 'TASK', what: 'porelo-checkout-migrate'),
      ],
      keeps: const <String>['/srv/checkout/project.yml'],
      unreviewed: deletionAnswers == DeleteOutcome.holdsWork ? const <String>['migrate'] : const <String>[],
      running: deletionAnswers == DeleteOutcome.tasksRunning
          ? const <String>['porelo-checkout-shell']
          : const <String>[],
      detail: refused ? 'nothing was removed' : '',
      // What it forgot with the project, as RemoveProject answers: its deploy keys and its signer.
      keys: dryRun == true || refused ? const <MachineDeployKey>[] : List<MachineDeployKey>.of(deployKeysMade),
      signer: dryRun == true || refused ? null : theMessageKey,
    );
  }

  /// Counts the emergency stops' holds set, so each new one has an id of its own, as porelod gives it.
  var _emergencies = 0;

  @override
  Future<Panicked> panic({bool? dryRun}) async {
    panics.add(dryRun == true);
    if (refusePanic && dryRun != true) {
      throw const Disconnected('the tunnel went away');
    }
    // As porelod: a stop writes its hold before it stops anything, keeping one that stands; a preview sets nothing.
    var hold = holdsNow?.holds?.where((each) => each.isEmergency).firstOrNull;
    if (dryRun != true && hold == null) {
      hold = StartsHold(
        kind: 'emergency',
        id: 'e-${++_emergencies}',
        since: '2026-12-10T18:00:00Z',
        by: 'person:socket',
      );
      sayHolds(HostHolds(holds: [...?holdsNow?.holds, hold], restartedAt: holdsNow?.restartedAt));
    }
    return Panicked.from(
      said(contract.PanicAnswer.fromJson, <String, dynamic>{
        if (hold != null)
          'hold': <String, dynamic>{'kind': hold.kind, 'id': hold.id, 'since': hold.since, 'by': ?hold.by},
        'tasks': <Map<String, dynamic>>[
          for (final task in _tasks)
            if (task.running)
              <String, dynamic>{
                'name': task.name,
                'helpers': task.helpers,
                'surviving': dryRun == true || nextPanic == null ? const <String>[] : nextPanic!.surviving,
              },
        ],
        'surviving': dryRun == true ? const <String>[] : nextPanic?.surviving ?? const <String>[],
        'previewed': dryRun == true,
      }),
    );
  }

  @override
  Stream<Prompt> prompts() {
    if (_lacks(PoreloFunction.egress, 'Prompts')) return Stream.error(const FeatureNotSupported('Prompts'));
    return asking.stream;
  }

  /// What waits for a person on this machine, as `Held` lists it. Set by the scenario.
  final List<HeldMessage> heldForAPerson = <HeldMessage>[];

  /// Porelo's words where it answers every release that the message cannot be sent, or null where it does not.
  String? notDeliverable;

  /// What `ReadHeld` answers, by the message's file name.
  final Map<String, HeldMessageRead> readable = <String, HeldMessageRead>{};

  /// Every decision sent with `Release`, in order.
  final List<({String task, String id, bool refuse})> released = <({String task, String id, bool refuse})>[];

  /// Set to be a daemon older than `Held`.
  bool withoutHeld = false;

  /// What happens to messages, as `Talk` streams it.
  final talking = StreamController<TalkEvent>.broadcast();

  @override
  Future<List<HeldMessage>> messagesHeld({String? task}) async {
    _mustOffer(PoreloFunction.messaging, 'Held');
    if (withoutHeld) throw const FeatureNotSupported('Held');
    return <HeldMessage>[
      for (final each in heldForAPerson)
        if (task == null || each.task == task) each,
    ];
  }

  @override
  Future<HeldMessageRead> readHeld(String task, String id) async =>
      readable[id] ??
      HeldMessageRead.from(
        said(contract.ReadHeldAnswer.fromJson, const <String, dynamic>{'outcome': 'NO_SUCH_MESSAGE'}),
      );

  @override
  Future<MessageRelease> release(String task, String id, {bool refuse = false, String? reason}) async {
    released.add((task: task, id: id, refuse: refuse));
    if (reason != null && reason.isNotEmpty) refusalReasons.add(reason);
    final index = heldForAPerson.indexWhere((each) => each.task == task && each.handle == id);
    if (index < 0) {
      return MessageRelease.from(
        said(contract.ReleaseAnswer.fromJson, const <String, dynamic>{'outcome': 'NO_SUCH_MESSAGE'}),
      );
    }
    final message = heldForAPerson[index];
    if (notDeliverable case final detail?) {
      return MessageRelease.from(
        said(contract.ReleaseAnswer.fromJson, <String, dynamic>{
          'outcome': 'NOT_DELIVERABLE',
          'message': message.message,
          'id': message.id,
          'detail': detail,
        }),
      );
    }
    final outcome = switch ((message.standing, refuse)) {
      ('held', false) => 'RELEASED',
      ('refused-by-filter', false) => 'DELIVERED_DESPITE_FILTER',
      (_, true) => 'REFUSED',
      _ => 'NOT_DELIVERABLE',
    };
    if (outcome != 'NOT_DELIVERABLE') heldForAPerson.removeAt(index);
    return MessageRelease.from(
      said(contract.ReleaseAnswer.fromJson, <String, dynamic>{
        'outcome': outcome,
        'message': message.message,
        'id': message.id,
        // As Porelo 347f122 words it: an incoming one released is checked again, never trusted.
        'detail': switch (outcome) {
          'NOT_DELIVERABLE' => 'the filter could not check it at all',
          'RELEASED' when message.direction == 'in' =>
            'it goes to this task at the next pass, which checks it as it checks every arrival - one held '
                "for its signature is held again unless its sender's key is trusted",
          _ => '',
        },
      }),
    );
  }

  @override
  Stream<TalkEvent> talk() {
    if (_lacks(PoreloFunction.messaging, 'Talk')) return Stream.error(const FeatureNotSupported('Talk'));
    return talking.stream;
  }

  /// The rooms of its conversations, by `project/conversation`; one not here has none. Set by the scenario.
  final Map<String, RoomMembers> roomsOf = <String, RoomMembers>{};

  /// Whom this machine recorded as joined, by `project/conversation`: never somebody only a start invited.
  final Map<String, List<MessageMember>> membersOf = <String, List<MessageMember>>{};

  /// What its `Node` says of the port a Matrix client reaches its homeserver at.
  MatrixPort matrixPortSaid = const MatrixPort(port: 18080);

  /// What reading a room, or a join, is refused with.
  Object? roomRefusal;
  Object? joinRefusal;

  /// Whether a join answers although the person does not stand in the room after it.
  bool joinLeavesOut = false;

  /// Held before every room is answered, where set.
  Completer<void>? roomsHeld;

  /// Every join asked for, in order.
  final List<({String project, String conversation, String person})> joins =
      <({String project, String conversation, String person})>[];

  @override
  Future<RoomMembers> roomMembers(String project, String conversation) async {
    await roomsHeld?.future;
    if (roomRefusal case final refusal?) throw refusal;
    return roomsOf['$project/$conversation'] ?? (throw DaemonRefusal('NoRoom', <String, dynamic>{'project': project}));
  }

  @override
  Future<MatrixPort> matrixPort() async => matrixPortSaid;

  @override
  Future<MessagesJoined> joinMessages(String project, String conversation, String person) async {
    joins.add((project: project, conversation: conversation, person: person));
    if (joinRefusal case final refusal?) throw refusal;
    final key = '$project/$conversation';
    final room = roomsOf[key]!;
    final user = '@$person:localhost';
    membersOf.putIfAbsent(key, () => <MessageMember>[]).add(MessageMember(person: person, user: user));
    if (!joinLeavesOut && !room.members.any((each) => each.id == user)) {
      roomsOf[key] = RoomMembers(
        room: room.room,
        members: <RoomMember>[
          ...room.members,
          RoomMember(id: user, shown: person, state: 'invite', kind: 'person'),
        ],
      );
    }
    return MessagesJoined(
      transport: 'matrix',
      shown: 'shown on a terminal',
      login: <String, String>{'homeserver': 'http://127.0.0.1:8008', 'user': user, 'room': room.room},
    );
  }

  @override
  Future<List<MessageMember>> messageMembers(String project, String conversation) async {
    await _answering();
    return List<MessageMember>.of(membersOf['$project/$conversation'] ?? const <MessageMember>[]);
  }

  /// The deploy keys this machine made, in order, as it answers them.
  final List<MachineDeployKey> deployKeysMade = <MachineDeployKey>[];

  /// Where each work repository's upstream is, by repository, as the project file says.
  final Map<String, String> workUpstreams = <String, String>{};

  Future<MachineDeployKey> deployKey(
    String project, {
    String? repository,
    String? upstream,
    bool? readOnly,
    bool renew = false,
  }) async {
    final own = repository == null;
    final made = MachineDeployKey(
      credential: 'deploy/$project/${repository ?? project}',
      repository: repository ?? project,
      upstream: upstream ?? workUpstreams[repository] ?? '',
      publicKey: 'ssh-ed25519 AAAAmachine-${repository ?? project} porelo@vm',
      fingerprint: 'SHA256:machine-${repository ?? project}',
      title: 'porelo vm $project/${repository ?? project}',
      // Read-only for the project's own repository, write access for a work repository.
      writeAccess: readOnly == null ? !own : !readOnly,
      made: true,
    );
    deployKeysMade.add(made);
    return made;
  }

  /// This machine's message key, as the daemon still names it in a removal's answer.
  MachineKey theMessageKey = const MachineKey(
    principal: 'porelo@vm',
    key: 'ssh-ed25519 AAAAmsg',
    line: 'porelo@vm ssh-ed25519 AAAAmsg',
    fingerprint: 'SHA256:msg',
  );

  /// The repositories worked on in the Default project, as `DefaultRepositories` answers them.
  List<DefaultRepository> inDefault = <DefaultRepository>[];

  /// What reading `default` throws, where set; every other read answers.
  Exception? defaultReadFails;

  /// Each repository `LeaveDefault` was asked for, in turn.
  final List<String> leftDefault = <String>[];

  /// Holds `LeaveDefault`'s answer back until completed, where set.
  Completer<void>? leaveHeld;

  /// Every address the interface asked to put into default, in order.
  final List<String> addedToDefault = <String>[];

  /// The repositories of `default` that took the addresses kept for a checkout's subtrees, each with its checkout.
  final List<(String, String)> addressesTakenFrom = <(String, String)>[];

  /// How a checkout named with a repository for `default` is refused, or null where it is taken.
  DaemonRefusal? checkoutRefused;

  /// Set, [addToDefault] puts a repository in but cannot keep the addresses of its checkout, as on a full disk, and
  /// calls this as it fails.
  void Function()? addressesNotKept;

  void _failToKeepAddresses(String? checkout) {
    final failing = addressesNotKept;
    if (checkout == null || failing == null) return;
    failing();
    throw const DaemonRefusal('Failed', <String, dynamic>{'message': 'the disk is full'});
  }

  @override
  Future<List<DefaultRepository>> defaultRepositories() async {
    _mustOffer(PoreloFunction.projects, 'DefaultRepositories');
    await _answering();
    if (defaultReadFails case final fault?) throw fault;
    return List<DefaultRepository>.of(inDefault);
  }

  @override
  Future<DefaultRepository> addToDefault(String upstream, {String? name, String? checkout}) async {
    addedToDefault.add(upstream);
    if (checkout != null) {
      if (checkoutRefused case final refusal?) throw refusal;
      addressesTakenFrom.add((upstream, checkout));
    }
    for (final each in inDefault) {
      if (each.upstream != upstream) continue;
      _failToKeepAddresses(checkout);
      return each;
    }
    final added = DefaultRepository(
      name: name ?? upstream.split(RegExp(r'[/:]')).last.replaceAll(RegExp(r'\.git$'), ''),
      upstream: upstream,
      checkout: '',
    );
    inDefault = <DefaultRepository>[...inDefault, added];
    _failToKeepAddresses(checkout);
    return added;
  }

  /// Refused while a task of default works on [name], as Porelo's LeaveDefault refuses it; taken out as
  /// [removeFromDefault] takes it out otherwise.
  @override
  Future<({bool removed, List<MachineDeployKey> keys})> leaveDefault(String name) async {
    leftDefault.add(name);
    if (leaveHeld case final held?) await held.future;
    final holding = <String>[
      for (final task in tasksNow)
        if (task.project == defaultProject && task.repository == name) task.name,
    ];
    if (holding.isNotEmpty) {
      throw DaemonRefusal('DefaultRepositoryInUse', <String, dynamic>{'name': name, 'tasks': holding});
    }
    return removeFromDefault(name);
  }

  @override
  Future<({bool removed, List<MachineDeployKey> keys})> removeFromDefault(String name) async {
    final before = inDefault.length;
    inDefault = <DefaultRepository>[
      for (final each in inDefault)
        if (each.name != name) each,
    ];
    // The key the machine made for it, as Porelo b08d211 answers it once it is forgotten.
    final forgotten = <MachineDeployKey>[
      for (final each in deployKeysMade)
        if (each.credential == 'deploy/$defaultProject/$name') each,
    ];
    return (removed: inDefault.length != before, keys: forgotten);
  }

  /// What `ignoreLineEndings` each review was asked with, null where it was not sent.
  final List<bool?> reviewedWithoutLineEndings = <bool?>[];

  /// The diff `Review` answers when line endings are left out.
  String theDiffWithoutLineEndings = '';

  /// The principal every answer of a fake machine's signature check names, so that an answer of any other check
  /// differs from it: the fake workspaces take a merge or a push only on this answer.
  static const signedHere = 'checked by the fake machine';

  /// The commits this machine was asked to check the signature of, with the signers it was told to allow.
  final List<({List<int> commit, List<String> allowedSigners})> signatureChecks =
      <({List<int> commit, List<String> allowedSigners})>[];

  /// Where set, the check refuses with it: the commit is not signed as asked.
  DaemonRefusal? signatureRefused;

  @override
  Future<({String fingerprint, String principal})> verifyCommitSignature(
    List<int> commit,
    List<String> allowedSigners,
  ) async {
    signatureChecks.add((commit: commit, allowedSigners: allowedSigners));
    if (signatureRefused case final refusal?) throw CommitSignatureRefused(refusal);
    return (fingerprint: 'the fake machine\'s fingerprint', principal: signedHere);
  }

  /// Pending work handed out as a bundle, and what was asked whether it landed.
  final List<String> bundlesTaken = <String>[];
  final List<({String name, String branch})> landedAsked = <({String name, String branch})>[];

  /// Whether the upstream holds what was merged: false says it did not land yet.
  bool itLands = true;

  /// The sentence Approve, Reject and Landed answer as `endUnkept`: the push's end could not be kept in its task's
  /// record. Null answers none.
  String? endUnkept;

  @override
  Future<({List<int> bundle, int bytes})> pendingBundle(
    String project,
    String name, {
    String? repository,
    String? branch,
  }) async {
    bundlesTaken.add(name);
    return (bundle: <int>[1, 2, 3], bytes: 3);
  }

  @override
  Future<({bool landed, String commit, String detail, String? endUnkept})> landed(
    String project,
    String name, {
    String? repository,
    required String branch,
  }) async {
    landedAsked.add((name: name, branch: branch));
    return itLands
        ? (landed: true, commit: 'c0ffee9', detail: '', endUnkept: endUnkept)
        : (
            landed: false,
            commit: '',
            detail: "it is not on the upstream's $branch yet: push the merge first",
            endUnkept: null,
          );
  }

  @override
  Future<ProjectFileSchema> projectFileSchema() async => const ProjectFileSchema(
    sections: <String, List<String>>{
      '': <String>['credentials', 'egress', 'image', 'limits', 'mail', 'project', 'repositories'],
      'project': <String>['name', 'security_class'],
    },
    open: <String>['credentials', 'repositories', 'mail.transports.<scheme>'],
    keys: <ProjectFileKey>[
      // As Porelo describes them (measured on 244), the ones a first project's form shows.
      ProjectFileKey(
        section: '',
        name: 'project',
        describe: 'Who the project is and how far its agents are trusted.',
        type: 'map',
        values: <String>[],
        defaultValue: '',
        required: true,
      ),
      ProjectFileKey(
        section: '',
        name: 'image',
        describe: 'What a task\'s container is built from.',
        type: 'map',
        values: <String>[],
        defaultValue: '',
        required: true,
      ),
      ProjectFileKey(
        section: 'project',
        name: 'name',
        describe: 'The project\'s name.',
        type: 'string',
        values: <String>[],
        defaultValue: '',
        required: true,
      ),
      ProjectFileKey(
        section: 'project',
        name: 'description',
        describe: 'For people: shown wherever the project is listed.',
        type: 'string',
        values: <String>[],
        defaultValue: '',
        required: false,
      ),
      ProjectFileKey(
        section: 'project',
        name: 'security_class',
        describe: 'How far the agent is trusted.',
        type: 'string',
        values: <String>['offline', 'guarded', 'online'],
        defaultValue: '',
        required: true,
      ),
      ProjectFileKey(
        section: 'image',
        name: 'from',
        describe: 'The image a task\'s container is built from.',
        type: 'string',
        values: <String>[],
        defaultValue: '',
        required: true,
      ),
      ProjectFileKey(
        section: 'image',
        name: 'package_sources',
        describe: 'Where apt fetches from.',
        type: 'list',
        values: <String>[],
        defaultValue: '[]',
        required: false,
      ),
    ],
  );

  /// Every draft a project file check was asked about, in order.
  final List<String> checkedDrafts = <String>[];

  @override
  Future<ProjectFileCheck> checkProjectFile(String text) async {
    checkedDrafts.add(text);
    // As Porelo answers it: a misspelt key is refused anywhere; an egress set this machine lacks only here.
    return ProjectFileCheck(
      refused: <String>[
        if (text.contains('secruity_class'))
          "project.yml: 'secruity_class' is not a setting; did you mean 'security_class'?",
      ],
      refusedHere: <String>[
        if (text.contains('internal-mirror')) "egress set 'internal-mirror' is not defined on this machine",
      ],
      warnings: const <String>[],
    );
  }

  /// Every watch of a host forge's pull requests asked of this machine, in order; a scenario answers or fails it.
  final List<FakePullRequestWatch> pullRequestWatches = <FakePullRequestWatch>[];

  /// Whether this machine's Porelo has no `WatchPullRequests`.
  bool withoutPullRequests = false;

  @override
  Stream<PullRequestsSeen> watchPullRequests(String project) {
    if (_lacks(PoreloFunction.gate, 'WatchPullRequests')) {
      return Stream.error(const FeatureNotSupported('WatchPullRequests'));
    }
    if (withoutPullRequests) return Stream<PullRequestsSeen>.error(const FeatureNotSupported('WatchPullRequests'));
    final watch = FakePullRequestWatch(project);
    pullRequestWatches.add(watch);
    return watch._said.stream;
  }

  /// Every push to central asked of this machine, in order: the project and the repositories named.
  final List<({String project, List<String>? repositories})> centralPushes =
      <({String project, List<String>? repositories})>[];

  /// What central answers the next push with instead of taking it; null where it takes it. Set by the scenario.
  DaemonRefusal? centralRefuses;

  @override
  Stream<CentralPushProgress> pushToCentral(String project, {List<String>? repositories}) async* {
    centralPushes.add((project: project, repositories: repositories));
    final refusal = centralRefuses;
    if (refusal != null) throw CentralPushRefusal.typed(refusal);
    final named =
        repositories ??
        [
          for (final each in theProjectsItHas.where((each) => each.name == project))
            for (final repository in each.repositoryStates) repository.name,
        ];
    for (final repository in named) {
      yield CentralPushProgress(repository: repository, stage: 'pushing');
      yield CentralPushProgress(repository: repository, stage: 'pushed');
    }
    // Central now holds what was pushed, and the machine says so from its next listing on.
    theProjectsItHas = <Project>[
      for (final each in theProjectsItHas)
        each.name != project
            ? each
            : Project(
                name: each.name,
                securityClass: each.securityClass,
                file: each.file,
                mirror: each.mirror,
                pending: each.pending,
                tasks: each.tasks,
                running: each.running,
                prepared: each.prepared,
                preparedState: each.preparedState,
                behind: each.behind,
                behindMeasured: each.behindMeasured,
                behindReason: each.behindReason,
                repositories: each.repositories,
                carried: each.carried,
                repositoryStates: <Repository>[
                  for (final repository in each.repositoryStates)
                    named.contains(repository.name)
                        ? Repository(
                            name: repository.name,
                            own: repository.own,
                            upstream: repository.upstream,
                            mirror: repository.mirror,
                            pending: repository.pending,
                            behind: repository.behind,
                            behindMeasured: repository.behindMeasured,
                            behindReason: repository.behindReason,
                            behindDetail: repository.behindDetail,
                            limits: repository.limits,
                            agent: repository.agent,
                            nickname: repository.nickname,
                            goesBy: repository.goesBy,
                            carriedHere: repository.carriedHere,
                            tasks: repository.tasks,
                            running: repository.running,
                            central: 'up-to-date',
                            ahead: 0,
                            aheadMeasured: DateTime.now().toUtc().toIso8601String(),
                          )
                        : repository,
                ],
              ),
    ];
    yield CentralPushProgress(pushed: named, upToDate: const <String>[]);
  }

  /// What the machine streams about authorizations a person has to grant; a scenario adds to it.
  final StreamController<AuthorizationNeeded> needing = StreamController<AuthorizationNeeded>.broadcast();

  /// What is open when the stream is asked for, streamed first, as the machine does.
  final List<AuthorizationNeeded> openAuthorizations = <AuthorizationNeeded>[];

  @override
  Stream<AuthorizationNeeded> authorizations() async* {
    _mustOffer(PoreloFunction.vault, 'Authorizations');
    for (final each in openAuthorizations) {
      yield each;
    }
    yield* needing.stream;
  }

  /// The entries a grant was asked for, in order.
  final List<String> authorizing = <String>[];

  /// Where the grant asked for last stands; a scenario adds what the machine answers.
  StreamController<AuthorizeProgress> granting = StreamController<AuthorizeProgress>();

  @override
  Stream<AuthorizeProgress> authorize(String name) {
    authorizing.add(name);
    granting = StreamController<AuthorizeProgress>();
    return granting.stream;
  }

  /// The credentials each start was given, beyond the project's own, in order.
  final List<Map<String, String>> startedWith = <Map<String, String>>[];

  /// Destinations on the machine, the one in force for each name first. Set by the scenario.
  final List<Destination> destinationsHere = <Destination>[];

  /// Every destination written, dry runs included, in order.
  final List<({String name, String upstream, String? authPrefix, bool dryRun})> destinationWrites =
      <({String name, String upstream, String? authPrefix, bool dryRun})>[];

  @override
  Future<List<Destination>> destinations() async {
    _mustOffer(PoreloFunction.vault, 'Destinations');
    await _answering();
    return List<Destination>.of(destinationsHere);
  }

  @override
  Future<({Destination destination, bool written})> writeDestination({
    required String name,
    required String upstream,
    String? label,
    String? authHeader,
    String? authPrefix,
    String? authQuery,
    bool dryRun = false,
  }) async {
    destinationWrites.add((name: name, upstream: upstream, authPrefix: authPrefix, dryRun: dryRun));
    // As the machine refuses it: a destination is reached over https only.
    if (!upstream.startsWith('https://')) {
      throw DaemonRefusal('DestinationRefused', <String, dynamic>{
        'message': "Destination '$name' must be reached over https, not '$upstream'",
      });
    }
    final written = Destination(
      name: name,
      label: label ?? name,
      upstream: upstream,
      authHeader: authHeader ?? 'Authorization',
      authPrefix: authPrefix ?? '',
      authQuery: authQuery ?? '',
      file: '/home/you/.local/share/porelo/destinations/$name.yaml',
      packaged: false,
      inForce: true,
    );
    if (!dryRun) {
      destinationsHere
        ..removeWhere((each) => each.name == name && !each.packaged)
        ..insert(0, written);
      for (var i = 0; i < destinationsHere.length; i++) {
        final each = destinationsHere[i];
        if (each.name == name && each.packaged) {
          destinationsHere[i] = Destination(
            name: each.name,
            label: each.label,
            upstream: each.upstream,
            authHeader: each.authHeader,
            authPrefix: each.authPrefix,
            authQuery: each.authQuery,
            file: each.file,
            packaged: true,
            inForce: false,
          );
        }
      }
    }
    return (destination: written, written: !dryRun);
  }

  @override
  Future<({bool removed, String file})> removeDestination(String name) async {
    final own = destinationsHere.where((each) => each.name == name && !each.packaged).firstOrNull;
    if (own == null) return (removed: false, file: '');
    destinationsHere.remove(own);
    // The package's own comes back into force once nothing of the person's is in its place.
    for (var i = 0; i < destinationsHere.length; i++) {
      final each = destinationsHere[i];
      if (each.name == name && each.packaged) {
        destinationsHere[i] = Destination(
          name: each.name,
          label: each.label,
          upstream: each.upstream,
          authHeader: each.authHeader,
          authPrefix: each.authPrefix,
          authQuery: each.authQuery,
          file: each.file,
          packaged: true,
          inForce: true,
        );
      }
    }
    return (removed: true, file: own.file);
  }

  /// Whom each task may address, by task. Set by the scenario.
  final Map<String, List<TalkPeer>> peersOf = <String, List<TalkPeer>>{};

  /// Every `Moderate` sent, in order, with the project it named.
  final List<({String task, String project, String name, bool? held, String? mode})> moderated =
      <({String task, String project, String name, bool? held, String? mode})>[];

  @override
  Future<List<TalkPeer>> peers(String task, String project) async =>
      List<TalkPeer>.of(peersOf[task] ?? const <TalkPeer>[]);

  @override
  Future<TalkPeer> moderate(String task, String project, String name, {bool? held, String? mode}) async {
    moderated.add((task: task, project: project, name: name, held: held, mode: mode));
    final peers = peersOf[task] ?? <TalkPeer>[];
    final at = peers.indexWhere((each) => each.name == name);
    final before = peers[at];
    final after = TalkPeer(
      name: before.name,
      address: before.address,
      trust: before.trust,
      perDay: before.perDay,
      mode: mode ?? before.mode,
      held: held ?? before.held,
    );
    peers[at] = after;
    return after;
  }

  @override
  Future<String?> decide(Prompt prompt, {required bool allow}) async {
    final refusal = refuseTheAnswer;
    if (refusal != null) throw refusal;
    decisions.add((key: prompt.key, allow: allow));
    await holdTheAnswer?.future;
    return notTakenBecause;
  }

  /// What is waiting at the gate. Set by the scenario.
  GateState theGate = GateState.from(
    said(contract.PendingAnswer.fromJson, const <String, dynamic>{
      'mirror': '/srv/checkout/.porelo/mirror',
      'mode': 'gatekeeping',
      'seededFrom': '',
      'pending': <Map<String, dynamic>>[
        <String, dynamic>{
          // The ref *under* `refs/porelo/incoming/`, which is what the contract answers and what
          // `Review`, `Approve` and `Reject` take. It was once the whole ref here —
          // a fixture describing something the daemon cannot produce.
          'name': 'migrate',
          'commit': '9a3c1f2e4b5d6a7c8e9f0a1b2c3d4e5f6a7b8c9d',
          'subject': 'Round to the nearest penny, not away from zero',
          'waiting': '4 minutes',
          'at': '2026-09-07T14:12:00Z',
          'fetch':
              'git fetch ssh://porelo@build-01/srv/checkout/.porelo/mirror '
              'refs/porelo/incoming/migrate:refs/remotes/porelo/migrate',
        },
      ],
    }),
  );

  /// What `Review` answers.
  String theDiff = '''
diff --git a/lib/money.dart b/lib/money.dart
--- a/lib/money.dart
+++ b/lib/money.dart
@@ -1,3 +1,3 @@
 class Money {
-  int get pennies => (value * 100).ceil();
+  int get pennies => (value * 100).round();
 }
''';

  /// How `Review` ranks the push's files, in the order to show them. Empty is a Porelo older than
  /// the ranked review.
  List<ReviewFile> theRanking = const <ReviewFile>[];

  /// What the task that pushed was asked, as `Review` answers it: null where the machine does not
  /// say, empty where the task was started without an instruction.
  String? theInstruction;

  /// The push's commits with who made each, as `Review` answers them; null where the machine does
  /// not say.
  List<ReviewCommit>? theCommits;

  /// What was approved, onto which branch, and from which repository — null where none was named.
  /// The commit each forward named as reviewed, in order; null where it named none.
  final List<String?> approvedCommits = <String?>[];

  final List<({String name, String? branch, String? repository})> approvals =
      <({String name, String? branch, String? repository})>[];

  /// What each repository's gate holds, where the project names repositories. One that is not here
  /// answers [theGate] for the project's own and nothing for any other.
  final Map<String, GateState> theGatesIn = <String, GateState>{};

  /// Repositories whose gate refuses to be read.
  final Map<String, DaemonRefusal> refuseTheGateIn = <String, DaemonRefusal>{};

  /// Every repository the gate was asked about, null where none was sent.
  final List<String?> gateAskedIn = <String?>[];

  /// Every repository `Review` was asked about, null where none was sent.
  final List<String?> reviewedIn = <String?>[];

  /// What was rejected.
  final List<String> rejections = <String>[];

  /// The commit each drop named as the one the person reviewed, in the order they came.
  final List<String> rejectedCommits = <String>[];

  /// Set to refuse the next gate call the way the daemon refuses one.
  DaemonRefusal? refuseTheGate;

  /// What `Egress` answers, in the order the sources granted them.
  List<EgressHost> theHostsItMayReach = <EgressHost>[
    EgressHost.from(
      said(contract.EgressHost.fromJson, const <String, dynamic>{
        'host': 'api.anthropic.com',
        'origin': 'agent an-agent',
      }),
    ),
    EgressHost.from(
      said(contract.EgressHost.fromJson, const <String, dynamic>{'host': 'github.com', 'origin': 'upstream'}),
    ),
    EgressHost.from(
      said(contract.EgressHost.fromJson, const <String, dynamic>{'host': 'pub.dev', 'origin': 'set dart-packages'}),
    ),
  ];

  /// What an agent asks for and is deliberately not given.
  List<String> theHostsItIsRefused = <String>['telemetry.example.test'];

  /// The sets installed on this machine.
  List<EgressSet> theSetsItHas = <EgressSet>[
    EgressSet.from(
      said(contract.EgressSet.fromJson, const <String, dynamic>{
        'name': 'dart-packages',
        'label': 'Dart packages',
        'domains': <String>['pub.dev', 'storage.googleapis.com'],
      }),
    ),
    EgressSet.from(
      said(contract.EgressSet.fromJson, const <String, dynamic>{
        'name': 'containers',
        'label': 'Container registries',
        'domains': <String>['registry.fedoraproject.org', 'quay.io', 'docker.io'],
      }),
    ),
  ];

  /// What the next change answers. The scenario sets it, including every refusal.
  EgressChange? nextChange;

  /// Every change asked for, and whether it was only a preview.
  final List<({List<String> addSets, bool preview})> changes = <({List<String> addSets, bool preview})>[];

  /// What the repository's `porelo.yml` takes away from what the project lets its work reach.
  List<RemovedSetting> theRepositoryRemoves = const <RemovedSetting>[];

  @override
  Future<(List<EgressHost>, List<String>, List<RemovedSetting>)> egressOf(
    String projectFile, {
    String? repository,
  }) async {
    _mustOffer(PoreloFunction.egress, 'Egress');
    await _answering();
    mustBeAProject(projectFile);
    egressAskedIn.add(repository);
    final adds = theRepositoryAdds[repository];
    if (adds != null) {
      return (<EgressHost>[...theHostsItMayReach, ...adds], theHostsItIsRefused, theRepositoryRemoves);
    }
    return (theHostsItMayReach, theHostsItIsRefused, theRepositoryRemoves);
  }

  @override
  Future<(List<EgressSet>, List<String>)> egressSets() async =>
      (theSetsItHas, <String>['/etc/porelo/egress.d', '/usr/share/porelo/egress.d']);

  @override
  Future<EgressChange> changeEgress(
    String projectFile, {
    List<String>? addSets,
    List<String>? removeSets,
    List<String>? addDomains,
    List<String>? removeDomains,
    bool? dryRun,
    String? repository,
  }) async {
    mustBeAProject(projectFile);
    egressChangedIn.add(repository);
    changes.add((addSets: addSets ?? <String>[], preview: dryRun == true));
    return nextChange ??
        EgressChange.from(
          said(contract.SetEgressAnswer.fromJson, <String, dynamic>{
            'outcome': dryRun == true ? 'PREVIEWED' : 'CHANGED',
            'opens': <Map<String, dynamic>>[
              for (final name in addSets ?? <String>[])
                for (final host in theSetsItHas.firstWhere((set) => set.name == name).domains)
                  <String, dynamic>{'host': host, 'origin': 'set $name'},
            ],
            'closes': <Map<String, dynamic>>[],
            'cost': '',
            'detail': '',
          }),
        );
  }

  /// What the next [widenTask] answers, preview or not. A scenario sets it, including every
  /// refusal, so `NOT_RUNNING` and `NO_PROJECT_FILE` can be produced without contriving a
  /// container.
  Widened? nextWidening;

  /// Every widening asked for, and how it was asked.
  final List<({String task, List<String> domains, Scope scope, bool preview})> widenings =
      <({String task, List<String> domains, Scope scope, bool preview})>[];

  @override
  Future<Widened> widenTask(String task, List<String> domains, {required Scope scope, bool? dryRun}) async {
    widenings.add((task: task, domains: domains, scope: scope, preview: dryRun == true));
    return nextWidening ??
        Widened.from(
          said(contract.WidenTaskAnswer.fromJson, <String, dynamic>{
            'outcome': dryRun == true ? 'PREVIEWED' : 'WIDENED',
            'opens': domains,
            'persisted': dryRun != true && scope == Scope.runAndProject,
            'detail': '',
          }),
        );
  }

  /// What the next [setClearance] answers. Set by the scenario.
  ClearanceSet? nextClearance;

  /// Every enforcement change asked for.
  final List<({String task, String mode, bool preview})> clearances = <({String task, String mode, bool preview})>[];

  @override
  Future<ClearanceSet> setClearance(String task, String mode, {bool? dryRun}) async {
    clearances.add((task: task, mode: mode, preview: dryRun == true));
    final was = _tasks.where((each) => each.name == task).map((each) => each.clearance).firstOrNull ?? '';
    if (nextClearance != null) return nextClearance!;
    return ClearanceSet(
      outcome: dryRun == true
          ? 'PREVIEWED'
          : was == mode
          ? 'UNCHANGED'
          : 'CHANGED',
      was: was,
      // Empty when nothing changed, exactly as the contract says.
      now: dryRun == true || was == mode ? '' : mode,
      detail: '',
    );
  }

  /// What the next [narrowTask] answers, preview or not. Set by the scenario.
  Narrowed? nextNarrowing;

  /// Every narrowing asked for, and how it was asked.
  final List<({String task, List<String> domains, Scope scope, bool preview})> narrowings =
      <({String task, List<String> domains, Scope scope, bool preview})>[];

  @override
  Future<Narrowed> narrowTask(String task, List<String> domains, {required Scope scope, bool? dryRun}) async {
    narrowings.add((task: task, domains: domains, scope: scope, preview: dryRun == true));
    return nextNarrowing ??
        Narrowed.from(
          said(contract.NarrowTaskAnswer.fromJson, <String, dynamic>{
            'outcome': dryRun == true ? 'PREVIEWED' : 'NARROWED',
            'closes': domains,
            // Two addresses per name, which is what a resolved host usually has. A scenario that
            // wants the zero case says so.
            'addresses': domains.length * 2,
            'persisted': dryRun != true && scope == Scope.runAndProject,
            'detail': '',
          }),
        );
  }

  @override
  Future<GateState> gateOf(String projectFile, {String? repository}) async {
    _mustOffer(PoreloFunction.gate, 'Pending');
    await _answering();
    mustBeAProject(projectFile);
    gateAskedIn.add(repository);
    final refusal = refuseTheGate ?? refuseTheGateIn[repository];
    if (refusal != null) throw refusal;
    final own = theProjectsItHas.where((each) => each.name == projectFile).firstOrNull?.repositories;
    if (repository == null || own == null || own.isEmpty || repository == own.first) {
      return theGatesIn[repository] ?? theGate;
    }
    return theGatesIn[repository] ??
        GateState.from(
          said(contract.PendingAnswer.fromJson, const <String, dynamic>{'mode': 'gatekeeping', 'pending': <Object>[]}),
        );
  }

  @override
  Future<PushReview> reviewOf(
    String projectFile,
    String name, {
    String? against,
    String? repository,
    bool? ignoreLineEndings,
  }) async {
    await _answering();
    mustBeAProject(projectFile);
    reviewedIn.add(repository);
    reviewedWithoutLineEndings.add(ignoreLineEndings);
    // The commit that waits under that name now, as the machine names what its review is of.
    final waiting = <PendingPush>[...theGate.pending, for (final gate in theGatesIn.values) ...gate.pending];
    return PushReview(
      commit: waiting.where((push) => push.name == name).firstOrNull?.commit,
      diff: ignoreLineEndings == true ? theDiffWithoutLineEndings : theDiff,
      log: 'commit 9a3c1f2\n\n    Round to the nearest penny',
      files: theRanking,
      asked: theInstruction,
      commits: theCommits,
      outsideSources: outsideSources,
    );
  }

  /// Each waiting push's review summary, by its name; a push named nowhere here answers the owner's review complete
  /// with nothing found, as an ordinary push does.
  final Map<String, ReviewSummary> theSummaries = <String, ReviewSummary>{};

  /// How long each summary takes to answer.
  Duration summariesTake = Duration.zero;

  /// Whether this machine's Porelo is older than the review summary, and answers MethodNotFound for it.
  bool summaryIsMissing = false;

  /// What every summary is refused with, where set.
  DaemonRefusal? refuseTheSummary;

  /// Every summary asked, by push name and commit, in order.
  final List<({String name, String commit, String? repository})> summariesAsked =
      <({String name, String commit, String? repository})>[];

  @override
  Future<ReviewSummary> reviewSummaryOf(
    String projectFile,
    String name, {
    required String repository,
    required String commit,
  }) async {
    // Slow on its own: a summary asked once a slow gate answered would otherwise still wait when that scenario ends.
    if (summariesTake > Duration.zero) await Future<void>.delayed(summariesTake);
    if (readsFail case final fault?) throw fault;
    mustBeAProject(projectFile);
    summariesAsked.add((name: name, commit: commit, repository: repository));
    if (summaryIsMissing) throw const FeatureNotSupported('ReviewSummary');
    if (refuseTheSummary case final refusal?) throw refusal;
    return theSummaries[name] ??
        const ReviewSummary(
          openFindings: 0,
          openThreads: 0,
          runs: <ReviewRun>[ReviewRun(name: 'owner review', completeness: 'complete', findings: 0)],
        );
  }

  /// Never paged: its `Review` answers every part whole, so any position asked is one it did not give.
  @override
  Future<ReviewPage> reviewPageOf(
    String projectFile,
    String name, {
    String? repository,
    required String commit,
    required String against,
    required bool ignoreLineEndings,
    required String part,
    required int from,
  }) async {
    await _answering();
    mustBeAProject(projectFile);
    throw const DaemonRefusal('InvalidParameter', <String, dynamic>{'parameter': 'from'});
  }

  /// The address whose forward is refused for its key until a key is declared for it; null where none is.
  String? refuseTheKeyFor;

  /// What the refusal says, as `PushRefused` carries it.
  Map<String, dynamic> theKeyRefusal = const <String, dynamic>{};

  /// Every key tried, as it was asked.
  final List<({String refspec, String source, String id, String? repository})> keysTried =
      <({String refspec, String source, String id, String? repository})>[];

  /// The keys a trial is accepted with.
  Set<String> keysTheForgeTakes = <String>{};

  /// Whether this machine's Porelo is older than trying a key.
  bool tryingIsMissing = false;

  @override
  Future<TriedPush> credentialTryPush(
    String project, {
    String? repository,
    required String refspec,
    required String source,
    required String id,
  }) async {
    if (tryingIsMissing) throw const FeatureNotSupported('CredentialTryPush');
    keysTried.add((refspec: refspec, source: source, id: id, repository: repository));
    final accepted = keysTheForgeTakes.contains(id);
    return TriedPush(
      accepted: accepted,
      fingerprint: id,
      message: accepted ? 'The dry run succeeded.' : 'The dry run was refused.',
    );
  }

  /// Every approval asked for, refused ones too, with what it named.
  final approvalsAsked = <({String? branch, String? commit})>[];

  /// Whether the waiting push was decided from another window, so this machine knows no such push any more.
  bool decidedElsewhere = false;

  /// What the next approval leaves a repository of the task as, by its directory; every other one is pushed.
  final releasesNext = <String, ({String state, String detail})>{};

  /// Whether this machine's answer to an approval names no repository, as one older than them does.
  bool saysNoSources = false;

  /// The changed files of the waiting push that no repository gets.
  List<String> outsideSources = <String>[];

  /// What the machine says of a task beyond its plain row, by the task's name.
  final _more = <String, Map<String, dynamic>>{};

  /// Says [more] of [work] from now on, beside what was said of it before.
  void sayOfTask(String work, Map<String, dynamic> more) {
    final all = _more.putIfAbsent(work, () => <String, dynamic>{})..addAll(more);
    publish(<Task>[
      for (final task in _tasks)
        if (task.name == work)
          Task.from(said(contract.Task.fromJson, <String, dynamic>{...wire(task), ...all}))
        else
          task,
    ]);
  }

  /// What the machine says of the repositories of [work].
  List<Map<String, dynamic>> sourcesOf(String work) =>
      (_more[work]?['sources'] as List<dynamic>? ?? const <dynamic>[]).cast<Map<String, dynamic>>();

  /// Changes what the machine says of the repository in [directory] of [work].
  void sayOfSource(String work, String directory, Map<String, dynamic> more) => sayOfTask(work, <String, dynamic>{
    'sources': <Map<String, dynamic>>[
      for (final each in sourcesOf(work))
        if (each['directory'] == directory) <String, dynamic>{...each, ...more} else each,
    ],
  });

  /// Releases the push [name] to each repository of its task and keeps what each got on the task, as the machine does;
  /// null for a task on one repository.
  List<Map<String, dynamic>>? _release(String name, String? branch) {
    final work = _tasks.where((each) => each.task == name && sourcesOf(each.name).isNotEmpty).firstOrNull?.name;
    if (work == null) return null;
    final released = <Map<String, dynamic>>[
      for (final each in sourcesOf(work))
        if ((releasesNext[each['directory']] ?? (state: 'pushed', detail: '')) case final next)
          <String, dynamic>{
            'directory': each['directory'],
            'address': each['address'],
            'branch': branch ?? each['branch'],
            'state': next.state,
            'commit': next.state == 'pushed' ? '5d1f0c3b7a9e2468ace013579bdf02468ace0135' : '',
            'at': next.state == 'pushed' ? '2026-01-02T03:04:05Z' : '',
            'detail': next.detail,
          },
    ];
    final pending = released.any((each) => each['state'] == 'refused' || each['state'] == 'uncertain');
    releasesNext.clear();
    sayOfTask(work, <String, dynamic>{
      'waiting': pending ? 1 : 0,
      'sources': <Map<String, dynamic>>[
        for (final (place, each) in sourcesOf(work).indexed) <String, dynamic>{...each, 'push': released[place]},
      ],
    });
    return released;
  }

  @override
  Future<ForwardedPush> approve(
    String projectFile,
    String name,
    String? branch, {
    String? repository,
    String? commit,
  }) async {
    mustBeAProject(projectFile);
    final refusal = refuseTheGate;
    if (refusal != null) throw refusal;
    // As Porelo answers it: refused before the forge is reached, until a single key is declared for the address.
    final address = refuseTheKeyFor;
    if (address != null &&
        !declared.any(
          (each) =>
              each.instance.address == _instanceOf(address)?.address &&
              (each.source == 'AGENT' || each.source == 'FILE'),
        )) {
      throw DaemonRefusal('PushRefused', theKeyRefusal);
    }
    approvalsAsked.add((branch: branch, commit: commit));
    if (decidedElsewhere) {
      throw DaemonRefusal('NoSuchPush', <String, dynamic>{'name': name});
    }
    final released = _release(name, branch);
    if (released != null && released.any((each) => each['state'] == 'refused' || each['state'] == 'uncertain')) {
      throw SourcePushRefused(DaemonRefusal('SourcePushRefused', <String, dynamic>{'name': name, 'sources': released}));
    }
    approvals.add((name: name, branch: branch, repository: repository));
    approvedCommits.add(commit);
    projectsListedAtTheGate = projectsListed;
    theGate = GateState.from(
      said(contract.PendingAnswer.fromJson, const <String, dynamic>{
        'mirror': '/srv/checkout/.porelo/mirror',
        'mode': 'gatekeeping',
        'seededFrom': '',
        'pending': <Map<String, dynamic>>[],
      }),
    );
    final made = branch == null;
    return ForwardedPush.from(
      said(contract.ApproveAnswer.fromJson, <String, dynamic>{
        'forwarded': made ? '' : name,
        'branch': branch ?? '',
        'endUnkept': ?endUnkept,
        if (!saysNoSources) 'sources': ?released,
        if (outsideSources.isNotEmpty) 'outsideSources': outsideSources,
      }),
    );
  }

  @override
  Future<({bool? told, String? endUnkept})> reject(
    String projectFile,
    String name, {
    required String reviewed,
    String? repository,
    String? reason,
  }) async {
    mustBeAProject(projectFile);
    rejections.add(repository == null ? name : '$repository:$name');
    rejectedCommits.add(reviewed);
    if (reason != null && reason.isNotEmpty) rejectionReasons.add(reason);
    theGate = GateState.from(
      said(contract.PendingAnswer.fromJson, const <String, dynamic>{
        'mirror': '/srv/checkout/.porelo/mirror',
        'mode': 'gatekeeping',
        'seededFrom': '',
        'pending': <Map<String, dynamic>>[],
      }),
    );
    return (told: !pushersTaskGone, endUnkept: endUnkept);
  }

  /// What the gate's record answers for a push, by its name; a push not named here is refused as unknown.
  final Map<String, PushEnd> pushEnds = <String, PushEnd>{};

  /// Set to fail `ReviewOpen` the way a daemon refuses it, one without the method does, or a lost connection does.
  Exception? refusePushEnd;

  /// Every push `ReviewOpen` was asked about, as `repository:name` or the bare name.
  final List<String> pushEndsAsked = <String>[];

  @override
  Future<PushEnd> pushEnd(String projectFile, String name, {String? repository}) async {
    mustBeAProject(projectFile);
    pushEndsAsked.add(repository == null ? name : '$repository:$name');
    final refusal = refusePushEnd;
    if (refusal != null) throw refusal;
    final end = pushEnds[name];
    if (end == null) throw const DaemonRefusal('PlaceUnreadable');
    return end;
  }

  /// Why a person dropped a push, in their words, as the machine was given them.
  final List<String> rejectionReasons = <String>[];

  /// Whether the task a waiting push came from is gone, so nobody can be told.
  bool pushersTaskGone = false;

  /// Why a person refused a message, in their words.
  final List<String> refusalReasons = <String>[];

  /// What a person wrote straight into a task's inbox.
  final List<({String task, String text})> toldByAPerson = <({String task, String text})>[];

  @override
  Future<String> tell(String task, String text) async {
    if (!_tasks.any((each) => each.name == task)) {
      throw DaemonRefusal('NoSuchTask', <String, dynamic>{'task': task});
    }
    toldByAPerson.add((task: task, text: text));
    return '/inbox/told-1.json';
  }

  @override
  Future<List<Log>> logsOf(String task) async => <Log>[
    for (final name in theLogsItHas)
      Log.from(
        said(contract.Log.fromJson, <String, dynamic>{
          'name': name,
          'bytes': 2048,
          'at': '2026-09-07T14:12:00Z',
          if (whatTheLogsHold[name] != null) 'what': whatTheLogsHold[name],
        }),
      ),
  ];

  /// What each task's terminal session shows, by task; none where the machine has no `Screen`.
  final Map<String, Screen> screens = <String, Screen>{};

  /// A refusal each task's Screen answers with while one is set.
  final Map<String, Object> screenRefusals = <String, Object>{};

  /// Screen replies held back until completed, by task: a slow machine, or one answering late.
  final Map<String, Completer<void>> screenHolds = <String, Completer<void>>{};

  /// The `last` of every Screen asked of each task, in order.
  final Map<String, List<int>> screenLastAsked = <String, List<int>>{};

  /// How many times a session's screen was asked for, by task.
  final Map<String, int> screensAsked = <String, int>{};

  /// What the daemon recorded of each task's terminal session: the source of Screen's `end` and of every page
  /// ScreenBefore gives. A task with none has no `end`, as a session the daemon records nothing of.
  final Map<String, SessionRecording> recordings = <String, SessionRecording>{};

  /// Tasks whose machine answers every ScreenBefore with an empty page that is not the start.
  final Set<String> screenBeforeEmptyNotAtStart = <String>{};

  /// A refusal each task's next ScreenBefore answers with, while one is set.
  final Map<String, DaemonRefusal> screenBeforeRefusals = <String, DaemonRefusal>{};

  /// Pages of earlier output held back until completed, by task.
  final Map<String, Completer<void>> screenBeforeHolds = <String, Completer<void>>{};

  /// Every recording position asked for, with the name it belongs to.
  final Map<String, List<({String of, int before})>> screenBeforeAsked = {};

  /// The `lines` of every ScreenBefore asked of each task, in order.
  final Map<String, List<int>> screenBeforeSizes = <String, List<int>>{};

  @override
  Future<Screen> screen(String task, {required int last, bool escapes = false}) async {
    screensAsked[task] = (screensAsked[task] ?? 0) + 1;
    (screenLastAsked[task] ??= <int>[]).add(last);
    await screenHolds[task]?.future;
    final refusal = screenRefusals[task];
    if (refusal != null) throw refusal;
    final shown = screens[task];
    final recording = recordings[task];
    if (recording != null) {
      final (lines, end) = recording.screen(last);
      return Screen(of: recording.of, lines: shown?.lines ?? lines, live: shown?.live ?? true, end: end);
    }
    if (shown == null) throw const FeatureNotSupported('Screen');
    return shown;
  }

  @override
  Future<ScreenPage> screenBefore(
    String task, {
    required String of,
    required int before,
    required int lines,
    bool escapes = false,
  }) async {
    (screenBeforeAsked[task] ??= []).add((of: of, before: before));
    (screenBeforeSizes[task] ??= <int>[]).add(lines);
    await screenBeforeHolds[task]?.future;
    final refusal = screenBeforeRefusals[task];
    if (refusal != null) throw refusal;
    final recording = recordings[task];
    if (recording == null || of != recording.of) {
      throw const DaemonRefusal('NoSuchLog', {});
    }
    if (screenBeforeEmptyNotAtStart.contains(task)) {
      return ScreenPage(lines: const <String>[], offset: before, atStart: false);
    }
    try {
      final page = recording.before(before, lines);
      return ScreenPage(lines: page.lines, offset: page.offset, atStart: page.atStart);
    } on BadPosition {
      throw DaemonRefusal('InvalidParameter', {'before': before});
    }
  }

  /// What each task used, by task; none where the machine has no `Usage`.
  final Map<String, Usage> usages = <String, Usage>{};

  /// How many times a task's usage was asked for, by task.
  final Map<String, int> usageAsked = <String, int>{};

  @override
  Future<Usage> usage(String task) async {
    _mustOffer(PoreloFunction.taskHistory, 'Usage');
    usageAsked[task] = (usageAsked[task] ?? 0) + 1;
    final used = usages[task];
    if (used == null) throw const FeatureNotSupported('Usage');
    return used;
  }

  /// Every tail asked for, with how much of its end and whether formatted.
  final List<({String task, String log, int? last, bool formatted})> tailsAsked =
      <({String task, String log, int? last, bool formatted})>[];

  /// Each formatted tail by its task: what a tile's console reads, separate from [tailing].
  final Map<String, StreamController<List<String>>> formattedTails = <String, StreamController<List<String>>>{};

  /// The lines the log holds before the first one its tail sends, oldest first. A position is a byte of the log:
  /// each line takes its UTF-8 length and one for the line end.
  List<String> earlierLines = <String>[];

  /// Every line the tail has sent, in order, which `LogBefore` serves from beside [earlierLines].
  final List<String> _written = <String>[];

  /// The positions this log handed out, in `Tail` chunks and in pages: the only ones `LogBefore` takes.
  final Set<int> _handed = <int>{};

  /// Every `LogBefore` asked, as the position and the lines asked for.
  final List<({int before, int lines})> logBeforeAsked = <({int before, int lines})>[];

  /// What `LogBefore` answers instead of a page while it is set, as the client raises it.
  Object? logBeforeRefusal;

  /// While set, `LogBefore` waits for it before it answers.
  Completer<void>? logBeforeHeld;

  /// Called as each `LogBefore` arrives, before it answers: where a test lets the log go on being written.
  Future<void> Function()? whileLogBefore;

  /// What `LogBefore` answers once a new run replaced the log: the daemon's `NoSuchLog`, or, from one that
  /// does not tell, a refusal of the position as `InvalidParameter`.
  Object replacedAnswer = const DaemonRefusal('NoSuchLog', <String, dynamic>{});

  /// Indexes of lines of the log that a formatted read hides, so that a page of them comes back with no lines.
  Set<int> hiddenLines = <int>{};

  int _logNumber = 0;

  /// The opaque name of the current log.
  String get logOf => 'log-$_logNumber';

  /// The log name sent with each earlier position.
  final List<String> logBeforeNames = <String>[];

  List<String> get _log => <String>[...earlierLines, ..._written];

  /// The byte position where line [index] of the log starts.
  int positionOf(int index) {
    final all = _log;
    var position = 0;
    for (var at = 0; at < index && at < all.length; at++) {
      position += utf8.encode(all[at]).length + 1;
    }
    return position;
  }

  /// A new run replaced the log: what it holds before its tail is [earlier] now, and the next `LogBefore` is
  /// refused as `NoSuchLog`, since the position it carries belongs to the old one.
  void replaceTheLog(List<String> earlier) {
    earlierLines = earlier;
    _written.clear();
    _handed.clear();
    _logNumber++;
  }

  LogChunk _chunkOf(List<String> lines) {
    final position = positionOf(earlierLines.length + _written.length);
    _handed.add(position);
    _written.addAll(lines);
    return LogChunk(lines, offset: position, of: logOf);
  }

  @override
  Stream<LogChunk> tailLog(String task, String log, {int? last, bool formatted = false}) {
    tailsAsked.add((task: task, log: log, last: last, formatted: formatted));
    _written.clear();
    if (formatted) {
      final tail = StreamController<List<String>>.broadcast();
      formattedTails[task] = tail;
      return tail.stream.map(_chunkOf);
    }
    tailing = StreamController<List<String>>();
    if (!theLogsItHas.contains(log)) {
      tailing.addError(const DaemonRefusal('NoSuchLog', <String, dynamic>{}));
      tailing.close();
    }
    return tailing.stream.map(_chunkOf);
  }

  @override
  Future<LogPage> logBefore(
    String task,
    String log, {
    required String of,
    required int before,
    required int lines,
    bool formatted = false,
  }) async {
    _mustOffer(PoreloFunction.taskHistory, 'LogBefore');
    logBeforeNames.add(of);
    logBeforeAsked.add((before: before, lines: lines));
    final hook = whileLogBefore;
    if (hook != null) await hook();
    if (of != logOf) {
      throw replacedAnswer;
    }
    const invalid = DaemonRefusal('InvalidParameter', <String, dynamic>{});
    // As the daemon does: a position it never handed out, or a page size it does not give, is refused.
    if (!_handed.contains(before) || lines < 1 || lines > 1000) throw invalid;
    final all = _log;
    // Where each line starts, summed once: a position is a byte, not a line.
    final starts = <int>[];
    var position = 0;
    for (final line in all) {
      starts.add(position);
      position += utf8.encode(line).length + 1;
    }
    final found = starts.indexOf(before);
    final end = found < 0 ? all.length : found;
    final first = end > lines ? end - lines : 0;
    final offset = first < starts.length ? starts[first] : 0;
    _handed.add(offset);
    final page = LogPage(
      lines: <String>[
        for (var at = first; at < end; at++)
          if (!formatted || !hiddenLines.contains(at)) all[at],
      ],
      offset: offset,
      atStart: first == 0,
    );
    final held = logBeforeHeld;
    if (held != null) await held.future;
    final refusal = logBeforeRefusal;
    if (refusal != null) throw refusal;
    return page;
  }

  /// What the machine has on it right now.
  List<Task> get tasksNow => _tasks;

  /// Changes what is on the machine, as a backend does when something elsewhere moves.
  void publish(List<Task> tasks) {
    _tasks = tasks;
    _changes.add(tasks);
  }

  /// Stops answering, as a tunnel does.
  void lose() => _changes.addError(const Disconnected('the tunnel went away'));

  /// Closes the change stream.
  Future<void> stop() async {
    // An ended watch was closed in its consumer's clock, which may already have stopped.
    await _changes.close();
    await asking.close();
    await talking.close();
    // Not awaited: a watch nobody listens to any more never says it is done.
    for (final watch in pullRequestWatches) {
      unawaited(watch._said.close());
    }
  }
}

/// One watch of a host forge's pull requests, as the machine answers it: driven by the scenario, never by a clock.
class FakePullRequestWatch {
  /// Constructor taking the project it was asked about.
  FakePullRequestWatch(this.project);

  /// The project it was asked about.
  final String project;

  final _said = StreamController<PullRequestsSeen>();

  /// Says the whole list open now, those seen to end since, and the repositories whose forge refused this round.
  void answer(
    List<HostPullRequest> open, {
    List<HostPullRequest> ended = const <HostPullRequest>[],
    List<HostPullRequestRefusal> refused = const <HostPullRequestRefusal>[],
  }) => _said.add(PullRequestsSeen(open: open, ended: ended, refused: refused));

  /// Ends it without an error, as a final reply would.
  void end() => unawaited(_said.close());

  /// Ends it with [error], as the machine ends a watch it cannot keep.
  void fail(Object error) {
    _said.addError(error);
    unawaited(_said.close());
  }
}

/// Records what would have been raised, so the rules can be judged without a notification daemon.
///
/// What is being tested is *when* something is said, what it says and what it stays quiet about.
/// The desktop's own machinery is not the requirement.
class RecordingNotifier implements Notifier {
  /// Everything raised, in order.
  final List<Announcement> raised = <Announcement>[];

  /// What acting on each one would do.
  final Map<String, VoidCallback> opening = <String, VoidCallback>{};

  @override
  String? problem;

  @override
  Future<void> raise(Announcement note, {required VoidCallback onOpened}) async {
    raised.add(note);
    opening[note.id] = onOpened;
  }

  /// Acts on the last one, as somebody clicking it would.
  void act() => opening[raised.last.id]?.call();
}

/// The pages of the start dialog, in their order.
enum StartPage {
  /// On which machine, and in which project.
  where,

  /// Which repository.
  repository,

  /// Who works on it, how, and on what.
  task,

  /// More credentials, and keeping it as a job.
  more,

  /// Every answer, and the start.
  review,
}

/// What one scenario's steps share.
class World {
  /// The backend under test.
  static late FakeBackend backend;

  static final _planningSources = Expando<WindowPlanningSource>();
  static final _planningBackends = Expando<FleetBackend>();

  /// The planning [backend]'s machine serves, kept as long as that backend is.
  static WindowPlanningSource planningOn(FleetBackend backend) {
    if (_planningSources[backend] case final source?) return source;
    final source = WindowPlanningSource(backend.label)
      ..onStarted = backend is FakeBackend ? backend.tookStoryWork : null
      ..stopsContainer = backend is FakeBackend ? (container) => unawaited(backend.stopTask(container)) : null;
    // The project's board as a planner gives it, with the agents its Reworking rule may run (planning.dart).
    source.boards['checkout'] = planningFixture();
    _planningBackends[source] = backend;
    return _planningSources[backend] = source;
  }

  /// The backend whose machine serves [source].
  static FleetBackend backendOfPlanning(PlannerSource source) => _planningBackends[source]!;

  /// The planner's list of [projects] as the machine of [backend] serves it, with the counts its stand-in was given,
  /// as the window's planner block reads them from the planner's list of projects.
  static List<ProjectRow> planningEntriesOn(FleetBackend backend, Iterable<String> projects) => [
    for (final project in projects)
      ProjectRow(
        name: project,
        state: ProjectRowState.open,
        needsYou: planningOn(backend).needsYouOf[project],
        atWork: planningOn(backend).atWorkOf[project],
      ),
  ];

  /// The planning the backend under test serves.
  static WindowPlanningSource get planning => planningOn(backend);

  /// Every watched machine as a provider of the planning it serves, named as the machine.
  ///
  /// A task is started by the stand-in of the machine whose planning ordered it, and runs on that machine.
  ///
  /// The window starts and reports as it does with the planner: its Start of an order is the stand-in's start, and the
  /// reports go to the stand-in of the provider that gave the offer.
  static MockPlanningClient planningClientOf(Machines machines) => MockPlanningClient(
    () => [
      // A machine listed and not watched yet, as while it reconnects, serves no planning.
      for (final machine in machines.all)
        if (machines.watching(machine) case final fleet?)
          PlanningProvider(
            name: machine.name,
            connected: fleet.reachability == Reachability.connected,
            projects: [for (final project in fleet.listedProjects) project.name],
            projectEntries: planningEntriesOn(fleet.backend, fleet.listedProjects.map((project) => project.name)),
            tracker: planningOn(fleet.backend),
            planner: planningOn(fleet.backend),
          ),
    ],
    changes: machines,
    currentProvider: () => machines.current.name,
    chosenProject: () => machines.watching(machines.current)?.selectedProject?.name,
  );

  /// The planning [machine] serves alone, as the planning block reads another machine's boards from that machine's
  /// own planner; the window reaches it over the machine's socket, the stand-in in memory. Named as that planner names
  /// itself, never as the machine, so nothing finds the machine by the provider's name.
  static MockPlanningClient planningClientOfMachine(Machines machines, String machine) => MockPlanningClient(
    () => [
      for (final each in machines.all)
        if (each.name == machine)
          if (machines.watching(each) case final fleet?)
            PlanningProvider(
              name: LocalPlanner.name,
              connected: fleet.reachability == Reachability.connected,
              projects: [for (final project in fleet.listedProjects) project.name],
              projectEntries: planningEntriesOn(fleet.backend, fleet.listedProjects.map((project) => project.name)),
              tracker: planningOn(fleet.backend),
              planner: planningOn(fleet.backend),
            ),
    ],
    changes: machines,
    currentProvider: () => LocalPlanner.name,
    chosenProject: () => machines.all
        .where((each) => each.name == machine)
        .map((each) => machines.watching(each)?.selectedProject?.name)
        .firstOrNull,
  );

  /// The rail's row of the board, of [machine] alone where one is named.
  static Finder boardRow({String? machine}) => _rowOf(BoardBlock.blockId, 'Board', machine);

  /// The rail's row of the plans, of [machine] alone where one is named.
  static Finder plansRow({String? machine}) => _rowOf(PlansBlock.blockId, 'Plans', machine);

  /// Found by its words: the place of a block's first row moves with the project shown and the stories in review.
  static Finder _rowOf(String block, String words, String? machine) => find.ancestor(
    of: find.text(words),
    matching: find.byWidgetPredicate(
      (widget) => switch (widget.key) {
        ValueKey<String>(:final value) => value.startsWith(
          machine == null ? 'rail block $block ' : 'rail block $block =${Uri.encodeComponent(machine)} ',
        ),
        _ => false,
      },
    ),
  );

  /// Presses the rail's row of the board and shows every story: while stories wait for review the row leads to those.
  static Future<void> pressBoardRow(WidgetTester tester) async {
    await tester.tap(boardRow());
    await settle(tester);
    if (boardPlace.filter == null) return;
    openBoard(boardPlace.filtered(null));
    await settle(tester);
  }

  /// Opens the board's block at [place].
  static void openBoard([BoardPlace place = const BoardPlace()]) => _openBlock(BoardBlock.blockId, place.written);

  /// Opens the plans' block at [place].
  static void openPlans([PlansPlace place = const PlansPlace()]) => _openBlock(PlansBlock.blockId, place.written);

  static void _openBlock(String block, String place) => shell.choosePlace(
    ShellPlace(
      Section.block,
      block: block,
      blockPlace: BlockPlace(machine: machines.current.name, place: place),
    ),
  );

  /// Where the board's block stands; fails where another page is shown.
  static BoardPlace get boardPlace => BoardPlace.of(_placeIn(BoardBlock.blockId));

  /// Where the plans' block stands; fails where another page is shown.
  static PlansPlace get plansPlace => PlansPlace.of(_placeIn(PlansBlock.blockId));

  static String _placeIn(String block) {
    expect(shell.place.block, block, reason: 'the page shown is the one of $block');
    return shell.place.blockPlace!.place;
  }

  /// What the window gave the board's block to ask it through.
  static late BlockHost boardHost;

  /// The planner both planning blocks of the window shown draw, [planningClientOf] its machines.
  static late MockPlanningClient planningClient;

  /// The projects the window told the planning are gone, in the order told.
  static final planningForgot = <String>[];

  /// What the window answered when it was asked to close, once it has.
  static Future<Object?>? closing;

  /// Where the appearance is remembered. It survives a restart within a scenario, which is what
  /// makes "still dark after a restart" a real check rather than a re-read of a field.
  static late MemorySettingsStore store;

  /// What the settings file answers a write with, or null where it takes one.
  static String? settingsRefuse;

  /// The interface's own preferences.
  static late Settings settings;

  /// Every machine being watched, and which one is being acted on.
  static late Machines machines;

  /// What is on the machine being acted on.
  static FleetModel get fleet => machines.fleet;

  /// Another machine, for the scenarios about reaching several.
  static late FakeBackend elsewhere;

  /// This computer's own Porelo, which a carry to a host reads its sources from and seals on.
  static late CarryingFakeBackend here;

  /// What is open and where the keyboard is.
  static late ShellModel shell;

  /// What this session has run.
  static late Operations operations;

  /// Where what was run is kept, so it survives a restart within a scenario.
  static late MemoryOperationsStore operationsStore;

  /// Every file the window asked the desktop to open.
  static final List<String> filesOpened = <String>[];

  /// What this session is reading.
  static late Logs logs;

  /// What is waiting at the gate.
  static late Gate gate;

  /// What the project being looked at may reach.
  static late Egress egress;

  /// What is being let through to work that is already running.
  static late Widening widening;

  /// What is being started.
  static late StartWork starting;

  /// Every forward the interface asked for, as it asked for it.
  ///
  /// Recorded rather than run. A widget test's clock does not carry process input and output —
  /// the same reason [FleetBackend] exists as a seam — so what the *frame* does is proven here
  /// and what `ssh` does is proven in `test/app/tunnel_test.dart`, against real sockets.
  static final List<List<String>> forwardsAsked = <List<String>>[];

  /// Forwards this interface still owns, by machine name.
  static final Set<String> forwardsHeld = <String>{};

  /// What the next forward does. A scenario sets it to make one fail the way `ssh` fails.
  static String? forwardsFailWith;

  /// Holds every forward's taking down until it completes, as a slow ssh does; null lets them go at once.
  static Completer<void>? dropsHeld;

  /// Forwards raised for a trial and not yet taken down, by machine name.
  static final Set<String> trialForwards = <String>{};

  /// Every line the interface asked a machine to run, in order. Recorded, never run.
  static final List<List<String>> startsAsked = <List<String>>[];

  /// What a start does. A scenario sets it to make one come back the way a failure comes back.
  static String? startFailsWith;

  /// Every stop line the interface ran on a machine, in order.
  static final List<List<String>> stopsAsked = <List<String>>[];

  /// What a stop answers when it fails; null when it works.
  static String? stopFailsWith;

  /// The uid a machine reports for the account logged in as, or null when it says nothing.
  static int? loginUid;

  /// Whether this computer has a Porelo of its own; it has, unless a scenario says not.
  static bool poreloIsInstalledHere = true;

  /// Every login whose uid the interface asked, by where it is.
  static final List<String> uidsAsked = <String>[];

  /// What agents the machine has.
  static late AgentInventory inventory;

  /// Cutting every form of access at once.
  static late EmergencyStop stopping;

  /// What the vault holds.
  static late Vault vault;

  /// Where this device keeps the keys that open a vault.
  static late MemoryDeviceKeyStore keys;

  /// Addresses opened in the browser, in order.
  static final opened = <Uri>[];

  /// Ports a login's reply was forwarded on, and the ones taken down again.
  static final forwards = <int>[];

  /// Why the next forward is refused, or null for raising it.
  static String? forwardRefused;

  /// Whether a held forward answers when it is tried.
  static bool forwardsAnswer = true;
  static final forwardsClosed = <int>[];

  /// What `known_hosts` holds, as the machine dialog sees it.
  static late FakeHostKeys hostKeys;

  /// Where a new machine's key goes, and what logging in to it as root answers.
  static late FakeMachineSetup setup;

  /// Whether a newer build has been installed underneath.
  static late NewerVersion newerVersion;

  /// The shells somebody has open inside running work.
  static late Sessions sessions;

  /// Removing what Porelo built for a project.
  static late ProjectDeletion deleting;

  /// Whether the machine being acted on can run anything.
  static late HostReadiness readiness;

  /// What the machine being acted on can authenticate against.
  static late Authentication authentication;

  /// How a machine connects out.
  static late Connections connections;

  /// The person's forge login, kept in memory, and the forge it reaches.
  static late ForgeConnection forges;
  static late FakeForge forge;

  /// The forges set up on this computer, as the settings would keep them.
  static late MemoryForgeEntries forgeEntries;
  static late MemoryForgeTokens forgeTokens;
  static late FakeWorkspace workspace;

  /// What the desktop's file dialog answers, or null for one put away.
  static String? pickedFile;

  /// What the desktop's folder dialog answers, or null for one put away.
  static String? pickedFolder;

  /// What the desktop's folder dialog fails with, as the platform says it, or null where it answers.
  static String? pickFolderFails;

  /// The desktop's folder dialog as [pickedFolder] and [pickFolderFails] say it answers.
  static Future<String?> pickAFolder({String? initialDirectory, String? title}) async {
    if (pickFolderFails case final words?) throw PlatformException(code: 'portal', message: words);
    return pickedFolder;
  }

  /// The folders of this computer that are git clones, each with the address its `origin` names.
  static final Map<String, String> clonesHere = <String, String>{};

  /// The refs a fetch brought into each clone here, `<folder> <ref>` to the commit.
  static final Map<String, String> refsHere = <String, String>{};

  /// Every git command run on this computer outside a terminal, as `<arguments> in <folder>`.
  static final List<String> gitRanHere = <String>[];

  /// Git on this computer as [clonesHere] and [refsHere] say the folders are.
  static Future<Ran> gitHere(
    String program,
    List<String> arguments, {
    String? inDirectory,
    Map<String, String> environment = const <String, String>{},
    String? input,
  }) async {
    final git = switch (program) {
      '/usr/bin/env' => gitOf(<String>[program, ...arguments]),
      'git' => arguments,
      _ => null,
    };
    gitRanHere.add('${(git ?? arguments).join(' ')} in $inDirectory');
    final origin = clonesHere[inDirectory];
    if (git == null || origin == null) return (code: 128, out: '', err: 'fatal: not a git repository');
    arguments = git;
    return switch (arguments) {
      ['symbolic-ref', ...] => (code: 0, out: 'main\n', err: ''),
      ['remote', 'get-url', 'origin'] => (code: 0, out: '$origin\n', err: ''),
      ['rev-parse', '--is-inside-work-tree'] => (code: 0, out: 'true\n', err: ''),
      ['remote', '-v'] => (code: 0, out: 'origin\t$origin (fetch)\norigin\t$origin (push)\n', err: ''),
      ['rev-parse', '--verify', '--quiet', final ref]
          when refsHere['$inDirectory ${ref.replaceAll('^{commit}', '')}'] != null =>
        (code: 0, out: '${refsHere['$inDirectory ${ref.replaceAll('^{commit}', '')}']}\n', err: ''),
      _ => (code: 1, out: '', err: ''),
    };
  }

  /// What has been backed up of the project being looked at.
  static late Backups backups;

  /// Taking a name back from work that is already running.
  static late Narrowing narrowing;

  /// What the work being looked at holds that never reached the gate.
  static late WorkHeld held;

  /// Every terminal a scenario opened, in the order they were opened.
  ///
  /// **The command is what these hold on to.** A widget test cannot prove that a pty is really a
  /// terminal — `test/app/pty_test.dart` does that against the kernel — so what is proven here is
  /// everything above it: which command was run against which machine, that what comes back
  /// reaches the screen, and what an ending is said to mean.
  static final List<FakeTerminal> terminals = <FakeTerminal>[];

  /// Where somebody was, so a restart can put them back.
  static late WhereYouWere whereYouWere;

  /// Whether the window has the planning screen's two blocks, over the stand-in's planning.
  static bool planningServed = true;

  /// Whether the planning blocks read other machines' boards from planners in memory, set before the app starts.
  /// Otherwise they reach each the window's way, which this window refuses for a machine it does not host, and which
  /// says when a machine was forgotten.
  static bool othersInMemory = false;

  /// The building blocks of the window beside the planning, made anew for each window; none unless a test gives some.
  static List<Block> Function(BlockHost Function(String id) hostOf)? makeBlocks;

  static BlockWindow? _blocks;

  /// The blocks of the window shown.
  static BlockWindow? get blocks => _blocks;

  static final _ended = Expando<bool>();

  /// Ends [blocks], once.
  static void endBlocks(BlockWindow? blocks) {
    if (blocks == null || (_ended[blocks] ?? false)) return;
    _ended[blocks] = true;
    blocks.dispose();
    // The block never disposes a planner it was handed: the world that handed it does.
    for (final client in _handedOthers[blocks] ?? const <MockPlanningClient>[]) {
      client.dispose();
    }
  }

  /// The planners of other machines handed to each window's planning blocks.
  static final _handedOthers = Expando<List<MockPlanningClient>>();

  /// The machines whose planner the current window's planning blocks asked for as another machine's, in order.
  static final planningOthersAsked = <String>[];

  /// Hands the planner in memory of another [machine], for the window's blocks to draw; the world ends it with them.
  static MockPlanningClient planningOfOther(String machine) {
    final client = planningClientOfMachine(machines, machine);
    planningOthersAsked.add(machine);
    _handed.add(client);
    return client;
  }

  static var _handed = <MockPlanningClient>[];

  static List<Block> _planning(BlockHost Function(String id) hostOf) {
    boardHost = hostOf(BoardBlock.blockId);
    planningClient = planningClientOf(machines);
    return [
      ...planningBlocks(hostOf, client: planningClient, othersOf: othersInMemory ? planningOfOther : null),
      _ForgetsRecorded(),
    ];
  }

  static void _makeTheBlocks() {
    endBlocks(_blocks);
    planningForgot.clear();
    planningOthersAsked.clear();
    _handed = <MockPlanningClient>[];
    _blocks = BlockWindow.of(
      (hostOf) => [if (planningServed) ..._planning(hostOf), ...?makeBlocks?.call(hostOf)],
      machines: machines,
      shell: shell,
      settings: settings,
      log: blockLog.add,
    );
    _handedOthers[_blocks!] = _handed;
  }

  /// What the window logged of its blocks.
  static final blockLog = <String>[];

  /// What would have been said to somebody not looking at the window.
  static late RecordingNotifier notifier;

  /// The rules about when to say it.
  static late Notifications notifications;

  /// One machine with two projects on it, one of them with work stopped.
  static List<Task> get work => <Task>[
    // Running and unattended, carrying its prompt.
    _task('porelo-checkout-shell', 'checkout', mode: 'UNATTENDED', prompt: 'Bring the schema up to date'),
    // A finished unattended run that kept what it was asked to do.
    // Its own ref is the one waiting at the gate, which `waiting` says on the task itself.
    // Nothing joins the two: this container's name is not that ref, and never was.
    _task(
      'porelo-checkout-migrate',
      'checkout',
      running: false,
      helpers: 0,
      mode: 'UNATTENDED',
      waiting: 1,
      prompt: 'Fix the rounding in Money.pennies and add a test for it',
    ),
    _task('porelo-billing-shell', 'billing', securityClass: 'offline', helpers: 1),
    // Started with enforcement off: nothing will ever be asked about what it reaches.
    _task('porelo-billing-audit', 'billing', helpers: 0, clearance: 'off'),
  ];

  /// A task as the machine lists it, for a step to put on the machine.
  static Task aTask(String name, String project, {String mode = ''}) => _task(name, project, mode: mode);

  /// A store nothing can read until its passphrase is given.
  static const lockedStore = VaultState(
    vault: '/home/somebody/.local/share/porelo/vault.bin',
    exists: true,
    credentials: <Credential>[],
    readable: false,
  );

  /// Running work in a conversation of its project: a plan's chat where its name begins with `plan-`.
  static Task aConversingTask(String name, String project, String conversation) => Task.from(
    said(contract.Task.fromJson, <String, dynamic>{...wire(_task(name, project)), 'conversation': conversation}),
  );

  /// An attended task of [agent] in [repository], named [task], running or stopped as the machine lists it.
  static Task anAgentsTask(String agent, String repository, String project, String task, {required bool running}) =>
      Task.from(
        said(contract.Task.fromJson, <String, dynamic>{
          ...wire(_task('porelo-$project-$task', project, running: running, mode: 'AGENT', agent: agent)),
          'repository': repository,
          'startAction': running ? 'RUNNING' : 'RESUME',
        }),
      );

  // Built from a wire-shaped map on purpose, so a fixture cannot describe a task the contract
  // could not actually deliver.
  static Task _task(
    String name,
    String project, {
    bool running = true,
    int helpers = 2,
    String securityClass = 'guarded',
    String clearance = 'prompt',
    String mode = '',
    String prompt = '',
    String agent = 'an-agent',
    int waiting = 0,
  }) => Task.from(
    said(contract.Task.fromJson, <String, dynamic>{
      'name': name,
      // The stand-in's own naming rule; the interface never derives this.
      'task': name.replaceFirst('porelo-$project-', ''),
      'project': project,
      'securityClass': securityClass,
      'state': running ? 'Up 4 minutes' : 'Exited (0) 12 minutes ago',
      'running': running,
      'helpers': helpers,
      'clearance': clearance,
      'mode': mode,
      'prompt': prompt,
      'waiting': waiting,
      'agent': agent,
      'workspace': 'own',
      'rights': <String>['push', 'reply'],
    }),
  );

  /// One blocked connection, as the daemon raises it.
  ///
  /// Wire-shaped, and driven by the scenario rather than by a clock: this is the one event with a
  /// deadline, and a flaky test of it is a flaky test of the thing that matters most.
  static Prompt blocked(String destination, {String task = 'porelo-checkout-shell', String? deadline}) {
    final parts = destination.split(':');
    return Prompt.from(
      said(contract.PromptsAnswer.fromJson, <String, dynamic>{
        'task': task,
        'key': 'tcp/$destination',
        'destination': parts.first,
        'protocol': 'tcp',
        'port': int.tryParse(parts.length > 1 ? parts[1] : '') ?? 0,
        'at': '2026-09-07T15:00:00Z',
        'prefix': 'egress/deny',
        'deadline': ?deadline,
      }),
    );
  }

  /// The same question a second time, carrying its answer.
  static Prompt settled(Prompt asked, String verdict) => Prompt.from(
    said(contract.PromptsAnswer.fromJson, <String, dynamic>{
      'task': asked.task,
      'key': asked.key,
      'destination': asked.destination,
      'protocol': asked.protocol,
      'port': asked.port,
      // Two things this field means: the block time on the question, the decision time here.
      'at': '2026-09-07T15:04:00Z',
      // Empty on an answer: nothing decided it a second time.
      'prefix': '',
      'verdict': verdict,
    }),
  );

  /// Replaces one task with the same task in a different activity.
  ///
  /// Wire-shaped, so a fixture cannot describe a task the contract could not deliver.
  static void theWorkIs(
    String name, {
    required String activity,
    String waitingFor = '',
    String since = '',
    bool running = true,
    Map<String, dynamic>? agentEnded,
    Map<String, dynamic>? ended,
    int waiting = 0,
    String mode = 'UNATTENDED',
  }) {
    final was = backend.tasksNow.firstWhere((task) => task.name == name);
    backend.publish(<Task>[
      for (final task in backend.tasksNow)
        if (task.name != name)
          task
        else
          Task.from(
            said(contract.Task.fromJson, <String, dynamic>{
              'name': was.name,
              'task': was.task,
              'project': was.project,
              'securityClass': was.securityClass,
              'state': running ? 'Up 4 minutes' : 'Exited (0) 12 minutes ago',
              'running': running,
              'startAction': running ? 'RUNNING' : 'RESUME',
              'helpers': was.helpers,
              'agent': 'an-agent',
              'mode': mode,
              'branch': 'refs/porelo/incoming/shell',
              'since': since,
              'activity': activity,
              'waitingFor': waitingFor,
              'repository': was.repository,
              'agentEnded': ?agentEnded,
              'ended': ?ended,
              'waiting': waiting,
              'workspace': ?was.workspace,
              'rights': ?was.rights,
            }),
          ),
    ]);
  }

  /// Makes the machine say [action] is what Start would do to [name], and why.
  static void theStartWouldBe(String name, String action, {String detail = ''}) {
    backend.publish(<Task>[
      for (final task in backend.tasksNow)
        if (task.name != name)
          task
        else
          Task.from(
            said(contract.Task.fromJson, <String, dynamic>{
              ...wire(task),
              'startAction': action,
              'startDetail': detail,
            }),
          ),
    ]);
  }

  /// Puts a backend behind the interface, and closes it when the scenario ends.
  static Future<void> startBackend(List<Task> tasks) async {
    organizationAtStart = null;
    backend = FakeBackend(tasks);
    addTearDown(backend.stop);
  }

  /// The organization the next [startApp] reads, where a scenario set one before it.
  static OrganizationSource? organizationAtStart;

  /// Builds the interface against that backend and connects it; its planning is the stand-in's unless
  /// [planningServed] is false, as in a window without the planning block.
  ///
  /// At a desktop size, because that is what this is: the default 800x600 test surface is a
  /// narrow window, and every scenario would have been judging the fallback layout by accident.
  static Future<void> startApp(
    WidgetTester tester, {
    bool settingsDropped = false,
    OrganizationSource? organizationSource,
    HostConnections? hostConnections,
    Future<HostAccess> Function(Settings settings)? hostAccess,
    bool planningServed = true,
    IdentityModel? identity,
  }) async {
    // The view rather than the surface, at a pixel ratio of one: the surface is set in *physical*
    // pixels, so a default ratio quietly turns a desktop window into a narrow one and every
    // scenario judges the fallback layout without saying so.
    if (planningServed != World.planningServed) {
      World.planningServed = planningServed;
      _makeTheBlocks();
    }
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    store = _SettingsHere();
    settingsRefuse = null;
    settings = Settings(store);
    // As the application does before anything reads it: marks are written only once the settings were read.
    await settings.load();
    shell = ShellModel();
    operationsStore = MemoryOperationsStore(file: File('/home/somebody/.local/state/porelo/operations.json'));
    filesOpened.clear();
    operations = _operationsFrom(operationsStore);
    logs = Logs();
    gate = Gate();
    egress = Egress();
    widening = Widening();
    starting = StartWork();
    inventory = AgentInventory();
    forwardsAsked.clear();
    forwardsHeld.clear();
    forwardsFailWith = null;
    dropsHeld = null;
    trialForwards.clear();
    startsAsked.clear();
    startFailsWith = null;
    stopsAsked.clear();
    stopFailsWith = null;
    loginUid = null;
    uidsAsked.clear();
    poreloIsInstalledHere = true;
    stopping = EmergencyStop();
    vault = Vault(keys: keys = MemoryDeviceKeyStore());
    newerVersion = NewerVersion(what: File('/tmp/porelo-not-a-build'));
    terminals.clear();
    deleting = ProjectDeletion();
    addTearDown(deleting.dispose);
    readiness = HostReadiness();
    addTearDown(readiness.dispose);
    authentication = Authentication();
    addTearDown(authentication.dispose);
    connections = Connections();
    forge = FakeForge();
    forgeTokens = MemoryForgeTokens();
    workspace = FakeWorkspace();
    forgeEntries = MemoryForgeEntries();
    forges = ForgeConnection(
      forgeTokens,
      entries: forgeEntries,
      openTerminal: (executable, arguments, {int columns = 80, int rows = 24}) {
        final terminal = FakeTerminal(<String>[executable, ...arguments]);
        terminals.add(terminal);
        return terminal;
      },
      forgeFor: (token, address) {
        forge.tokensTried.add(token);
        // Each token its own forge, as GitHub(token) is: a dialog that kept the old one is caught.
        return forge.keysOnlyWith == null ? forge : _ForgeWithToken(forge, token);
      },
      workspaceFor: (repository, token) {
        workspace.repository = repository;
        // Each repository and token its own clone, as ProjectWorkspace(repository, token) is: a page
        // that asks for every row's clone, and a dialog that kept the old token, are both caught.
        return _WorkspaceWithToken(workspace, token, repository);
      },
    );
    pickedFile = null;
    pickedFolder = null;
    pickFolderFails = null;
    clonesHere.clear();
    refsHere.clear();
    gitRanHere.clear();
    opened.clear();
    forwards.clear();
    forwardsClosed.clear();
    forwardRefused = null;
    forwardsAnswer = true;
    raiseLoginForward = (machine, port) async {
      if (forwardRefused case final words?) throw ForwardRefused(words);
      forwards.add(port);
      return _RecordedForward(() => forwardsClosed.add(port));
    };
    HomeserverForwards.answering = (port) async => forwardsAnswer;
    // What a press would have opened in the browser, recorded rather than opened.
    openLink = (address) async => opened.add(address);
    addTearDown(connections.dispose);
    backups = Backups();
    addTearDown(backups.dispose);
    narrowing = Narrowing();
    addTearDown(narrowing.dispose);
    held = WorkHeld();
    addTearDown(held.dispose);
    sessions = Sessions(
      openTerminal: (executable, arguments, {int columns = 80, int rows = 24}) {
        final terminal = FakeTerminal(<String>[executable, ...arguments]);
        terminals.add(terminal);
        return terminal;
      },
    );
    addTearDown(sessions.dispose);
    notifier = RecordingNotifier();
    notifications = Notifications(notifier, settings)
      ..watchOperations(operations, open: (operation) => shell.openOperation(operation.id));
    addTearDown(notifications.dispose);
    await notifications.load();
    elsewhere = FakeBackend(<Task>[_task('porelo-shared-shell', 'shared')])..nodeId = 'node-b';
    addTearDown(elsewhere.stop);
    here = CarryingFakeBackend(const <Task>[])..nodeId = 'node-here';
    addTearDown(here.stop);

    // One machine to begin with, and a second only when a scenario asks. Reaching several is
    // only the machine scenarios, and every scenario that does not care must not pay for it.
    hostKeys = FakeHostKeys();
    final setupHome = Directory.systemTemp.createTempSync('world-setup-');
    addTearDown(() => setupHome.deleteSync(recursive: true));
    setup = FakeMachineSetup(setupHome);
    machines = Machines(
      settings,
      reach: (machine) => machine.name == 'elsewhere' ? elsewhere : backend,
      tunnels: FakeTunnels(),
      hostKeys: hostKeys,
      setup: setup,
      poreloIsInstalledHere: () => World.poreloIsInstalledHere,
    );
    await machines.load();
    addTearDown(() => machines.dispose());
    // After the machines exist: it is about where somebody is, and nobody is anywhere yet.
    blockLog.clear();
    _makeTheBlocks();
    addTearDown(() {
      endBlocks(_blocks);
      _blocks = null;
      makeBlocks = null;
      World.planningServed = true;
      World.othersInMemory = false;
    });
    whereYouWere = WhereYouWere(settings, machines, shell, hasBlock: (id) => _blocks?.blocks.named(id) != null);
    await whereYouWere.restore();
    addTearDown(whereYouWere.dispose);
    addTearDown(operations.dispose);
    addTearDown(logs.dispose);

    // As the application does it: every machine, including one added later.
    notifications.watchMachines(machines, open: (_) => shell.goTo(Section.attention));
    final composedHostAccess = hostAccess == null ? null : await hostAccess(settings);

    await tester.pumpWidget(
      _EndsTheBlocks(
        _blocks,
        PoreloApp(
          machines: machines,
          shell: shell,
          settings: settings,
          operations: operations,
          logs: logs,
          gate: gate,
          notifications: notifications,
          egress: egress,
          widening: widening,
          starting: starting,
          inventory: inventory,
          stopping: stopping,
          vault: vault,
          newerVersion: newerVersion,
          sessions: sessions,
          deleting: deleting,
          readiness: readiness,
          authentication: authentication,
          connections: connections,
          forges: forges,
          settingsDropped: settingsDropped,
          organizationSource: organizationSource ?? organizationAtStart,
          hostConnections: hostConnections,
          hostAccess: composedHostAccess,
          pickAFile: ({String? initialDirectory, String? title}) async => pickedFile,
          pickAFolder: pickAFolder,
          runGitHere: gitHere,
          thisComputer: () => here,
          backups: backups,
          narrowing: narrowing,
          held: held,
          blocks: _blocks,
          identity: identity,
        ),
      ),
    );
    await settle(tester);
  }

  static Operations _operationsFrom(OperationsStore store) => Operations(
    store: store,
    open: (path) async => filesOpened.add(path),
    // Written at once: a timer still pending when a scenario ends fails it.
    saveDelay: Duration.zero,
  );

  /// Closes the window and opens it again, keeping what was stored.
  static Future<void> restartApp(WidgetTester tester) async {
    await operations.flush();
    operations = _operationsFrom(operationsStore);
    await operations.load();
    notifications.watchOperations(operations, open: (operation) => shell.openOperation(operation.id));
    final reopened = Settings(store);
    await reopened.load();
    settings = reopened;
    shell = ShellModel();

    // A real restart builds everything again, so a test that kept the models would be asserting
    // that nothing was lost rather than that anything was restored. Everything that survives
    // survives because it was written down.
    whereYouWere.dispose();
    endBlocks(_blocks);
    _blocks = null;
    machines.dispose();
    machines = Machines(
      settings,
      reach: (machine) => machine.name == 'elsewhere' ? elsewhere : backend,
      tunnels: FakeTunnels(),
      hostKeys: hostKeys,
      poreloIsInstalledHere: () => World.poreloIsInstalledHere,
    );
    await machines.load();
    _makeTheBlocks();
    whereYouWere = WhereYouWere(settings, machines, shell, hasBlock: (id) => _blocks?.blocks.named(id) != null);
    await whereYouWere.restore();

    await tester.pumpWidget(const SizedBox.shrink());
    // As the application does it: every machine, including one added later.
    notifications.watchMachines(machines, open: (_) => shell.goTo(Section.attention));

    await tester.pumpWidget(
      _EndsTheBlocks(
        _blocks,
        PoreloApp(
          machines: machines,
          shell: shell,
          settings: settings,
          operations: operations,
          logs: logs,
          gate: gate,
          notifications: notifications,
          egress: egress,
          widening: widening,
          starting: starting,
          inventory: inventory,
          stopping: stopping,
          vault: vault,
          newerVersion: newerVersion,
          sessions: sessions,
          deleting: deleting,
          readiness: readiness,
          authentication: authentication,
          connections: connections,
          forges: forges,
          pickAFile: ({String? initialDirectory, String? title}) async => pickedFile,
          pickAFolder: pickAFolder,
          runGitHere: gitHere,
          thisComputer: () => here,
          backups: backups,
          narrowing: narrowing,
          held: held,
          blocks: _blocks,
        ),
      ),
    );
    await settle(tester);
  }

  /// Builds the interface again with whatever the scenario has just replaced.
  static Future<void> rebuild(WidgetTester tester) async {
    await tester.pumpWidget(
      _EndsTheBlocks(
        _blocks,
        PoreloApp(
          machines: machines,
          shell: shell,
          settings: settings,
          operations: operations,
          logs: logs,
          gate: gate,
          notifications: notifications,
          egress: egress,
          widening: widening,
          starting: starting,
          inventory: inventory,
          stopping: stopping,
          vault: vault,
          newerVersion: newerVersion,
          sessions: sessions,
          deleting: deleting,
          readiness: readiness,
          authentication: authentication,
          connections: connections,
          forges: forges,
          pickAFile: ({String? initialDirectory, String? title}) async => pickedFile,
          pickAFolder: pickAFolder,
          runGitHere: gitHere,
          thisComputer: () => here,
          backups: backups,
          narrowing: narrowing,
          held: held,
          blocks: _blocks,
        ),
      ),
    );
    await settle(tester);
  }

  /// Goes to the start dialog's "More options", where more credentials and keeping it as a job are.
  static Future<void> openMoreOptions(WidgetTester tester) => toStartStep(tester, StartPage.more);

  /// The title of the step the open start dialog shows.
  static const startSteps = <String>[
    'Machine & project',
    'Repositories',
    'The task',
    'More options',
    'Check and start',
  ];

  /// The step the start dialog stands on, as its mark names it.
  static String startStepShown(WidgetTester tester) {
    final marks = find.byWidgetPredicate(
      (each) => switch (each.key) {
        ValueKey<String>(:final value) => value.startsWith('wizard-at '),
        _ => false,
      },
    );
    return tester.widget<Semantics>(marks).properties.label!.split(': ').last;
  }

  /// Chooses the checkout at [path] of the machine the start runs on, in the window's own dialog.
  static Future<void> chooseACheckout(WidgetTester tester, String path) async {
    await tapInView(tester, 'default-checkout');
    final at = path.lastIndexOf('/');
    await tester.enterText(find.byKey(const Key('folder-filter')), path.substring(0, at));
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    await tapInView(tester, 'folder $path');
    await tester.tap(find.byKey(const Key('folder-use')));
    await settle(tester);
  }

  /// Chooses in the open start dialog the [machine], where one is named, and the [project] the work goes to, and goes
  /// on to the repositories.
  static Future<void> chooseWhereItRuns(WidgetTester tester, {String? machine, required String project}) async {
    if (machine != null) await chooseAtTheStart(tester, 'start-machine', machine);
    await chooseAtTheStart(tester, 'start-project', project);
    await toStartStep(tester, StartPage.repository);
  }

  /// Chooses [name] in the list [id] of the start dialog's first step, `start-machine` or `start-project`.
  static Future<void> chooseAtTheStart(WidgetTester tester, String id, String name) async {
    await toStartStep(tester, StartPage.where);
    await tapInView(tester, '$id-field');
    await tapInView(tester, '$id $name');
  }

  /// Goes to [step] of the open start dialog, by *Next* and *Back* as a person does; nothing where no start dialog is
  /// open. A step that holds what comes after it fails the test, unless it [mayBeHeld].
  static Future<void> toStartStep(WidgetTester tester, StartPage step, {bool mayBeHeld = false}) async {
    // By its name: a machine that offers less has fewer steps.
    int? shown() {
      if (find.byType(StartWorkDialog).evaluate().isEmpty) return null;
      final at = startSteps.indexOf(startStepShown(tester));
      return at < 0 ? null : at;
    }

    for (var at = shown(); at != null && at != step.index;) {
      final button = find.byKey(Key(at < step.index ? 'wizard-next' : 'wizard-back'));
      if (button.evaluate().isEmpty || tester.widget<ButtonStyleButton>(button).onPressed == null) {
        if (mayBeHeld) return;
        fail('the start dialog does not go on from step ${at + 1} to ${step.name}');
      }
      await tester.tap(button);
      await settle(tester);
      final now = shown();
      if (now == at) fail('the start dialog stays on step ${at + 1}');
      at = now;
    }
  }

  /// Presses the start on the start dialog's review.
  static Future<void> pressStart(WidgetTester tester) async {
    await toStartStep(tester, StartPage.review);
    await tester.tap(find.byKey(const Key('start-go')));
    await settle(tester);
  }

  /// Goes back in the start dialog to the step it is left from.
  static Future<void> toItsLeaving(WidgetTester tester) async {
    final back = find.descendant(of: find.byType(StartWorkDialog), matching: find.byKey(const Key('wizard-back')));
    while (back.evaluate().isNotEmpty) {
      await tester.tap(back);
      await settle(tester);
    }
  }

  /// Whether the project's repository called [name] is ticked in the start dialog; null where it is not offered.
  static bool? ofTheProjectChosen(WidgetTester tester, String name) {
    final box = find.descendant(
      of: find.byKey(ValueKey<String>('start-project-repository $name')),
      matching: find.byType(Checkbox),
    );
    return box.evaluate().isEmpty ? null : tester.widget<Checkbox>(box).value;
  }

  /// Opens the choice of a credential in the start dialog, where it is not open.
  static Future<void> addACredential(WidgetTester tester) async {
    await openMoreOptions(tester);
    if (find.byKey(const Key('start-credential-add')).evaluate().isNotEmpty) {
      await tapInView(tester, 'start-credential-add');
    }
  }

  /// Leaves the start dialog, answering its question where it asks about what was given.
  static Future<void> leaveTheStart(WidgetTester tester) async {
    await toItsLeaving(tester);
    await tester.tap(
      find.descendant(of: find.byType(StartWorkDialog), matching: find.byKey(const Key('wizard-leave'))),
    );
    await settle(tester);
    await confirmLeaving(tester);
  }

  /// Answers the question whether to leave a wizard, where it is asked.
  static Future<void> confirmLeaving(WidgetTester tester) async {
    final confirm = find.byKey(const Key('wizard-confirm-leave'));
    if (confirm.evaluate().isEmpty) return;
    await tester.tap(confirm);
    await settle(tester);
  }

  /// The drop-down that offers a choice — by the key its entry carries, [id], or by its [words] — or
  /// null when no field on screen offers it.
  static ChoiceField<dynamic>? fieldOffering(WidgetTester tester, {String? id, String? words}) {
    for (final element in find.byWidgetPredicate((widget) => widget is ChoiceField).evaluate()) {
      final field = element.widget as ChoiceField<dynamic>;
      if (field.choices.any((each) => (id != null && each.id == id) || (words != null && each.label == words))) {
        return field;
      }
    }
    return null;
  }

  /// Chooses [words] — an option of whichever drop-down offers it, or else whatever says it.
  static Future<void> chooseWords(WidgetTester tester, String words) async {
    if (fieldOffering(tester, words: words) == null) await _anAdministratorThere(tester);
    final field = fieldOffering(tester, words: words);
    if (field == null) {
      // Scrolled to first, as a person would: a tap below the fold misses without failing.
      await tester.ensureVisible(find.text(words));
      await tester.pump();
      await tester.tap(find.text(words));
      await settle(tester);
      return;
    }
    final choice = field.choices.firstWhere((each) => each.label == words);
    await choose(tester, field.id, choice.id!);
  }

  /// Chooses the entry whose key is [choice] in whichever drop-down on screen offers it.
  static Future<void> pick(WidgetTester tester, String choice) async {
    if (fieldOffering(tester, id: choice) == null) await _anAdministratorThere(tester);
    final field = fieldOffering(tester, id: choice);
    expect(field, isNotNull, reason: 'nothing on screen offers $choice');
    await World.choose(tester, field!.id, choice);
  }

  /// Answers the wizard's first question, where it asks and nothing answered it yet: an administrator,
  /// to whom every way to reach a machine is offered. A scenario about one who is not says so.
  static Future<void> _anAdministratorThere(WidgetTester tester) async {
    final asked = find.byKey(const Key('machine-admin'));
    if (asked.evaluate().isEmpty) return;
    if (find.byKey(const Key('machine-kind-choice')).evaluate().isNotEmpty) return;
    await choose(tester, 'machine-admin', 'machine-admin-yes');
  }

  /// Chooses the entry [choice] in the drop-down [field]: opened, then the entry pressed. The open
  /// list draws each entry twice — the one shown and the one in the menu — so the last is pressed.
  static Future<void> choose(WidgetTester tester, String field, String choice) async {
    await tester.ensureVisible(find.byKey(Key(field)));
    await tester.pump();
    await tester.tap(find.byKey(Key(field)));
    await settle(tester);
    await tester.tap(find.descendant(of: find.byKey(Key(choice)).last, matching: find.byType(Text)));
    await settle(tester);
    // A tap in an open menu that lands on its neighbor chooses that one, quietly.
    final chosen = tester.widget<ChoiceField<Object?>>(
      find.ancestor(of: find.byKey(Key(field)), matching: find.byWidgetPredicate((each) => each is ChoiceField)),
    );
    expect(chosen.choices.where((each) => each.value == chosen.value).map((each) => each.id), [
      choice,
    ], reason: 'choosing $choice in $field');
  }

  /// Puts a message in [task]'s mailbox that waits for a person, readable in full, and answers it.
  static HeldMessage holdAMessage({
    required String task,
    required String peer,
    required String text,
    required String standing,
    required String reason,
    String direction = 'out',
  }) {
    final number = backend.heldForAPerson.length + 1;
    final fields = <String, dynamic>{
      'task': task,
      'standing': standing,
      'message': 'msg-$number.json',
      'id': 'id-$number',
      'role': 'ROLE_AGENT',
      'peer': peer,
      'kind': 'question',
      'at': '2026-09-29T07:0$number:00Z',
      'reason': reason,
      'direction': direction,
    };
    final message = HeldMessage.from(said(contract.HeldMessage.fromJson, fields));
    backend.heldForAPerson.add(message);
    backend.readable[message.message] = HeldMessageRead.from(
      said(contract.ReadHeldAnswer.fromJson, <String, dynamic>{
        ...fields,
        'outcome': 'FOUND',
        'text': <String>[text],
      }),
    );
    return message;
  }

  /// Taps what [key] names in a dialog, scrolled into view first: a long answer pushes the
  /// buttons below the fold, and a tap there lands on nothing.
  static Future<void> tapInView(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(Key(key)));
    await tester.pump();
    await tester.tap(find.byKey(Key(key)));
    await settle(tester);
  }

  /// Goes on to the machine wizard's second page when its first is still showing, so a step that
  /// fills in where a machine is works whichever page a scenario left open.
  static Future<void> onTheWizardsSecondPage(WidgetTester tester) async {
    final next = find.byKey(const Key('wizard-next'));
    if (next.evaluate().isEmpty) return;
    await tester.tap(next);
    await settle(tester);
  }

  /// Scrolls the last pane from its top until [target] is on screen. A pane's list builds only
  /// what is near the view, so a control scrolled away is not there to be found, let alone tapped.
  static Future<void> reach(WidgetTester tester, Finder target) async {
    final list = find.byType(Scrollable).last;
    final position = tester.state<ScrollableState>(list).position;
    position.jumpTo(position.minScrollExtent);
    await tester.pump();
    await tester.scrollUntilVisible(target, 100, scrollable: list);
    // Into the middle: at the very edge it can sit under the status line and a tap lands there.
    await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
    await tester.pump();
  }

  /// Brings [repository]'s row on the project's page into the tree: one the machine does not carry is folded under
  /// *Not carried here*, which is opened for it.
  static Future<void> showRepository(WidgetTester tester, String repository) async {
    final fold = find.byKey(const ValueKey('project-repositories-not-carried-fold'));
    if (find.byKey(Key('repository-$repository')).evaluate().isEmpty && fold.evaluate().isNotEmpty) {
      await tester.tap(fold);
      await settle(tester);
    }
  }

  /// Chooses [what] (`sync`, `backups`, `opens`, `reach`, `start-in`) from [repository]'s row menu
  /// on the project's page.
  static Future<void> fromARepositorysMenu(WidgetTester tester, String repository, String what) async {
    await showRepository(tester, repository);
    await tester.tap(find.byKey(Key('repository-menu $repository')));
    await settle(tester);
    await tester.tap(find.byKey(Key('$what-$repository')));
    await settle(tester);
  }

  /// Redraws until things have stopped moving.
  ///
  /// Not [WidgetTester.pumpAndSettle]: an operation that is still running shows a spinner, and an
  /// animation with no end means pumpAndSettle never returns. Two frames, the second long enough
  /// to carry a dialog transition, is all any of this needs.
  static Future<void> settle(WidgetTester tester) async {
    // Three frames, not two: a theme change animates, and the frame that ends the animation is
    // not the frame that draws its result.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 350));
  }

  /// Whatever has been put on the clipboard since [watchTheClipboard].
  static final List<String> copied = <String>[];

  /// Listens for anything copied, which crosses a platform channel rather than staying in Dart.
  static void watchTheClipboard(WidgetTester tester) {
    copied.clear();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map<Object?, Object?>)['text']! as String);
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
  }

  /// The theme the interface is actually drawn with.
  static ThemeData themeInUse(WidgetTester tester) => Theme.of(tester.element(find.byType(Scaffold).first));
}

/// Forwards, recorded rather than raised.
///
/// The frame is judged on what it asks for, what it says, and what it lets go of. Starting a real
/// `ssh` here would make every scenario a test of somebody's network; the process itself has its
/// own tests against real sockets.
/// The arguments [command] gives git, once its leading `/usr/bin/env -u NAME …` is taken off; null where it runs no git.
List<String>? gitOf(List<String> command) {
  var at = command.isNotEmpty && command.first == '/usr/bin/env' ? 1 : 0;
  while (at + 1 < command.length && command[at] == '-u') {
    at += 2;
  }
  return at < command.length && command[at] == 'git' ? command.sublist(at + 1) : null;
}

/// A terminal that never starts anything.
///
/// It is the seam [SessionChannel] exists for: what is above it — which command, against which
/// machine, what reaches the screen, and what an ending says — is the requirement, and none of it
/// needs a process.
class FakeTerminal implements SessionChannel {
  /// Constructor taking the command it stands in for.
  FakeTerminal(this.command);

  /// What would have been run.
  final List<String> command;

  /// What was typed into it, in order.
  final List<String> typed = <String>[];

  /// The sizes it was told about, most recent last.
  final List<String> sizes = <String>[];

  /// Whether this side closed it.
  bool closed = false;

  final StreamController<List<int>> _output = StreamController<List<int>>.broadcast();
  final Completer<int> _ended = Completer<int>();

  @override
  Stream<List<int>> get output => _output.stream;

  @override
  Future<int> get ended => _ended.future;

  @override
  void send(String input) => typed.add(input);

  @override
  void resize({required int columns, required int rows}) => sizes.add('${columns}x$rows');

  @override
  Future<void> close() async {
    closed = true;
    if (!_ended.isCompleted) _ended.complete(129);
  }

  /// Makes the far end print something.
  void prints(String words) => _output.add(utf8.encode(words));

  /// Makes the far end go away with [code].
  void endsWith(int code) {
    if (!_ended.isCompleted) _ended.complete(code);
  }
}

/// A forward raised for a trial, which says when it is taken down.
class _TrialTunnel extends Tunnel {
  _TrialTunnel(super.machine);

  @override
  Future<void> drop() async {
    World.trialForwards.remove(machine.name);
    state = TunnelState.idle;
  }
}

/// Host keys as a person's `known_hosts` would have them: every host known, unless a scenario says
/// one is not.
class FakeHostKeys implements HostKeys {
  /// Destinations whose host key is not known yet.
  final Set<String> unknown = <String>{};

  /// What was written to `known_hosts`, by host.
  final List<String> written = <String>[];

  /// Every destination asked about.
  final List<String> asked = <String>[];

  /// Destinations for which another key than the one shown is known.
  final Set<String> changed = <String>{};

  /// The fingerprint every unknown host shows.
  static const fingerprint = '256 SHA256:uNiQuEfInGeRpRiNtOfThEbUiLdMaChInE0123456789 (ED25519)';

  @override
  Future<HostKeyCheck> check(String destination) async {
    asked.add(destination);
    final host = destination.split('@').last;
    if (!unknown.contains(destination)) {
      return HostKeyCheck(destination: destination, host: host, known: true);
    }
    return HostKeyCheck(
      destination: destination,
      host: host,
      known: false,
      changed: changed.contains(destination),
      knownIn: changed.contains(destination) ? const <String>['~/.ssh/known_hosts'] : const <String>[],
      scanned: const <String>['|1|hashed ssh-ed25519 AAAA'],
      fingerprints: const <String>[fingerprint],
    );
  }

  @override
  Future<void> accept(HostKeyCheck check) async {
    written.add(check.host);
    unknown.remove(check.destination);
  }
}

/// Preparing a new machine with the real `ssh-keygen`, into a home of its own, and a root login
/// that does what the scenario says.
class FakeMachineSetup extends MachineSetup {
  FakeMachineSetup(this.home) : super(home: home.path, run: _atOnce);

  @override
  Future<PersonAgentIdentity> identityFromAgent() async {
    const key = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';
    final file = File('${home.path}/.ssh/person.pub');
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(key);
    return PersonAgentIdentity(publicKey: key, publicFile: file.path);
  }

  /// The real programs, run synchronously: a widget test's clock never lets an asynchronous process
  /// come back, and a synchronous one needs no clock at all.
  static Future<ProcessResult> _atOnce(List<String> command, {String? input}) async =>
      Process.runSync(command.first, command.sublist(1));

  /// The home whose `~/.ssh` the keys go to.
  final Directory home;

  /// Every line run on a machine as the machine named it, in order; none reaches a real machine.
  final ranOnTheMachine = <List<String>>[];

  /// What a line run on a machine answers; held open while it is not completed.
  Future<({int code, String said})> Function(List<String> command) onTheMachine = (_) async => (code: 0, said: '');

  @override
  Future<({int code, String said})> runOnTheMachine(List<String> command) {
    ranOnTheMachine.add(command);
    return onTheMachine(command);
  }

  /// What logging in as root answers, or null for a login that works.
  String? rootLoginFails;

  /// Every root login tried: the host, and the key it used.
  final List<({String host, String key})> rootLogins = <({String host, String key})>[];

  @override
  Future<String?> loginAsRoot(String host, String keyFile) async {
    rootLogins.add((host: host, key: keyFile));
    return rootLoginFails;
  }

  /// Every value stored on a machine: the command, and how long the value was — never the value.
  final List<({List<String> command, int length})> stored = <({List<String> command, int length})>[];

  /// What storing answers, or null for a store that worked.
  String? storingFails;

  @override
  Future<String?> storeOnTheMachine(List<String> command, String value) async {
    stored.add((command: command, length: value.length));
    return storingFails;
  }

  /// Every script run as root, in order.
  final List<String> asRootRan = <String>[];

  /// What allowing the key for the work user says when it fails, or null when it works.
  String? allowFails;

  /// How the setup script's `--show` ends, and how running it ends.
  int showEnds = 0;
  int prepareEnds = 0;

  /// What the setup script's `--list --json` prints.
  String lists =
      '{"packages": ['
      '{"name": "porelo-agent-claude", "kind": "agent", "description": "Claude Code", '
      '"installed": false, "version": "1.0.0~snapshot.12"}, '
      '{"name": "porelo-agent-omp", "kind": "agent", "description": "oh-my-pi", '
      '"installed": false, "version": ""}, '
      '{"name": "porelo-message-transport-matrix", "kind": "transport", '
      '"description": "Matrix transport", "installed": true, "version": "1.0.0"}, '
      '{"name": "porelo-matrix-homeserver", "kind": "homeserver", '
      '"description": "A Matrix homeserver on this machine", "installed": true, "version": "1.0.0"}]}';

  /// What the setup script's `--show` prints.
  String shows =
      "The script shown has the SHA-256 aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.\n"
      "useradd --create-home agent\napt-get install -y porelo\nloginctl enable-linger agent";

  @override
  Future<ProcessResult> asRoot(String host, String keyFile, String script) async {
    asRootRan.add(script);
    if (script.contains('--list --json')) {
      if (showEnds == 3) {
        return ProcessResult(0, 3, '', 'This is Arch Linux, which this script does not know.');
      }
      return ProcessResult(0, 0, lists, lists.contains('[]') ? 'nothing yet - no package declares it' : '');
    }
    if (script.contains('--show')) {
      return ProcessResult(
        0,
        showEnds,
        showEnds == 3 ? '' : shows,
        showEnds == 3 ? 'This is Arch Linux, which this script does not know.' : '',
      );
    }
    if (script.contains('\nbash /root/porelo-setup.sh --user')) {
      return ProcessResult(0, prepareEnds, 'agents exists\nporelo installed', '');
    }
    if (script.contains('authorized_keys') && allowFails != null) {
      return ProcessResult(0, 1, '', allowFails!);
    }
    return ProcessResult(0, 0, '', '');
  }

  @override
  Future<ProcessResult> asRootLive(
    String host,
    String keyFile,
    String script,
    void Function(String line) onLine,
  ) async {
    final hold = holdRoot;
    if (hold != null) {
      onLine('Reading package lists...');
      await hold.future;
    }
    final result = await asRoot(host, keyFile, script);
    for (final line in '${result.stdout}'.split('\n')) {
      if (line.isNotEmpty) onLine(line);
    }
    return result;
  }

  /// Set to keep a root script running until it is completed.
  Completer<void>? holdRoot;

  /// What `porelo setup` says when it fails, or null when it works.
  String? registeringFails;

  /// What `porelo doctor` answers when it refuses, or null when it passes.
  ProcessResult? doctorRefuses;

  /// Every command run as the work user.
  final List<String> asUserRan = <String>[];

  /// Whether the package porelo-matrix-homeserver is installed, as its unit answers.
  bool homeserverInstalled = true;

  @override
  Future<ProcessResult> asUser(String alias, String command) async {
    asUserRan.add(command);
    return switch (command) {
      'porelo setup' when registeringFails != null => ProcessResult(0, 1, '', registeringFails!),
      'id -u' => ProcessResult(0, 0, '1001\n', ''),
      'porelo doctor' => doctorRefuses ?? ProcessResult(0, 0, 'transports  OK  matrix\nready', ''),
      'systemctl --user show porelo-matrix-homeserver -p LoadState --value' => ProcessResult(
        0,
        0,
        homeserverInstalled ? 'loaded\n' : 'not-found\n',
        '',
      ),
      _ => ProcessResult(0, 0, '', ''),
    };
  }
}

/// [FakeForge] reached with one token: everything is the forge's, and adding a key is asked with
/// this token, not the last one connected.
class _ForgeWithToken implements Forge {
  _ForgeWithToken(this._forge, this._token);

  final FakeForge _forge;
  final String _token;

  @override
  String get name => _forge.name;
  @override
  Future<ForgeAccount> whoAmI() => _forge.whoAmI();
  @override
  Future<List<ForgeRepository>> repositories() => _forge.repositories();
  @override
  Future<bool> hasProjectFile(ForgeRepository repository) => _forge.hasProjectFile(repository);
  @override
  Future<ForgeRepository> repository(String fullName) => _forge.repository(fullName);
  Future<List<ForgeDeployKey>> deployKeys(String repository) => _forge.deployKeys(repository);
  @override
  Future<List<String>> branches(String repository) => _forge.branches(repository);
  @override
  Future<List<String>> hostKeyFingerprints() => _forge.hostKeyFingerprints();
  @override
  Future<List<ForgeSigningKey>> signingKeys(String login) => _forge.signingKeys(login);
  Future<String?> whyNoKeys(String repository) => _forge.whyNoKeys(repository);
  Future<ForgeDeployKey> addDeployKey(
    String repository, {
    required String title,
    required String key,
    required bool readOnly,
  }) => _forge._addDeployKey(repository, title: title, key: key, readOnly: readOnly, token: _token);
  Future<void> removeDeployKey(String repository, int id) => _forge.removeDeployKey(repository, id);
}

/// [FakeWorkspace] of one repository reached with one token: everything else is the clone's, and a
/// push goes with this token.
class _WorkspaceWithToken implements ProjectWorkspace {
  _WorkspaceWithToken(this._clone, this._token, this.repository);

  final FakeWorkspace _clone;

  /// The token git pushes with, or null where git goes by the person's SSH key.
  final String? _token;

  @override
  bool get byKey => _token == null;
  @override
  String get gitAddress => byKey ? repository.sshUrl : repository.httpsUrl;

  @override
  String get sshDirectory => _clone.sshDirectory;
  @override
  final ForgeRepository repository;
  @override
  String get root => _clone.root;
  @override
  String get folder => '$root/${repository.fullName}';
  @override
  String get projectFile => '$folder/project.yml';
  @override
  Future<void> open() => _clone.open();
  @override
  Future<String?> read() => _clone.read();
  @override
  Future<void> write(String text) => _clone.write(text);
  @override
  Future<String> diff() => _clone.diff();
  @override
  Future<List<SigningKey>> signingKeys() => _clone.signingKeys();
  @override
  Future<String> takeBundle(List<int> bundle, String name) => _clone.takeBundle(bundle, name);
  @override
  Future<String> mergeAndPush(
    String name,
    String message,
    SigningKey key, {
    required String login,
    required CommitSignatureCheck check,
  }) => _clone.mergeAndPush(name, message, key, login: login, check: check);
  @override
  Future<String?> readFile(String name) => _clone.readFile(name);
  @override
  Future<void> writeFile(String name, String text) => _clone.writeFile(name, text);
  @override
  Future<String> commitAndPush(
    String message,
    SigningKey key, {
    required String login,
    required CommitSignatureCheck check,
    List<String> files = const <String>['project.yml'],
  }) async {
    await _clone._checked(check, key, login, message);
    return _clone._commitAndPush(message, key, login: login, files: files, token: _token);
  }
}

class FakeTunnels extends Tunnels {
  final Map<String, Tunnel> _mine = <String, Tunnel>{};

  String _sshConfigFor(String host) {
    final written = World.machines.setup.entryWrittenFor(host)?.keyFile;
    return written == null ? 'identityfile ~/.ssh/id_ed25519\n' : 'identityfile $written\n';
  }

  @override
  Tunnel? of(Machine machine) => _mine[machine.name];

  @override
  bool manages(Machine machine) => _mine.containsKey(machine.name);

  @override
  Future<bool> raiseFor(Machine machine) async {
    // A machine somebody else forwarded is left alone: nothing started, nothing owned.
    if (!machine.needsATunnel) return true;
    final tunnel = _mine.putIfAbsent(machine.name, () => Tunnel(machine));
    World.forwardsAsked.add(tunnel.command);
    World.forwardsHeld.add(machine.name);
    final failing = World.forwardsFailWith;
    if (failing != null) {
      final explained = whySshRefused(failing, machine.host, sshConfig: _sshConfigFor(machine.host));
      tunnel
        ..state = TunnelState.down
        ..problem = explained ?? failing;
      notifyListeners();
      return false;
    }
    tunnel
      ..state = TunnelState.up
      ..problem = null;
    notifyListeners();
    return true;
  }

  @override
  Future<int?> loginUidAt(String host) async {
    World.uidsAsked.add(host);
    return World.loginUid;
  }

  @override
  Future<Started> startPoreloOn(Machine machine) async {
    // A machine with no host behind it is refused before anything is run, by the real thing.
    if (!machine.canBeStartedHere) return super.startPoreloOn(machine);
    World.startsAsked.add(Tunnels.startCommandFor(machine));
    final failing = World.startFailsWith;
    if (failing != null) return Started(went: false, words: failing);
    // The daemon that was missing is there now, so the try that follows finds it.
    World.backend.absent = null;
    return const Started(went: true, words: 'started porelod itself');
  }

  @override
  Future<Started> stopPoreloOn(Machine machine) async {
    if (!machine.needsATunnel) return super.stopPoreloOn(machine);
    World.stopsAsked.add(Tunnels.stopCommandFor(machine));
    final failing = World.stopFailsWith;
    if (failing != null) return Started(went: false, words: failing);
    // Nothing serves on the forward any more, so the try that follows finds nobody there.
    final backend = World.machines.of(machine).backend;
    if (backend is FakeBackend) backend.absent = const Disconnected('Connection refused');
    return const Started(went: true, words: 'stopped by systemd');
  }

  @override
  Future<Tunnel> trial(Machine machine) async {
    final tunnel = _TrialTunnel(machine);
    World.forwardsAsked.add(tunnel.command);
    World.trialForwards.add(machine.name);
    final failing = World.forwardsFailWith;
    tunnel
      ..state = failing == null ? TunnelState.up : TunnelState.down
      ..problem = failing;
    return tunnel;
  }

  @override
  Future<void> raiseAgainIfItDropped(Machine machine) async {
    if (_mine[machine.name]?.state != TunnelState.down) return;
    await raiseFor(machine);
  }

  @override
  Future<void> dropFor(Machine machine) async {
    await World.dropsHeld?.future;
    if (_mine.remove(machine.name) != null) World.forwardsHeld.remove(machine.name);
    notifyListeners();
  }

  @override
  Future<void> dropEverything() async {
    for (final name in _mine.keys) {
      World.forwardsHeld.remove(name);
    }
    _mine.clear();
    notifyListeners();
  }
}

/// [task] as the machine would send it.
Map<String, dynamic> wire(Task task) => <String, dynamic>{
  'name': task.name,
  'task': task.task,
  'label': task.label,
  'project': task.project,
  'securityClass': task.securityClass,
  'state': task.state,
  'running': task.running,
  'helpers': task.helpers,
  'agent': task.agent,
  'mode': task.mode.name,
  'prompt': task.prompt,
  'branch': task.branch,
  'since': task.since,
  'activity': task.activity.name,
  'waitingFor': task.waitingFor,
  'clearance': task.clearance,
  'waiting': task.waiting,
  'startAction': task.startAction.name,
  'startDetail': task.startDetail,
  'phase': task.phase,
  'repository': task.repository,
  'workspace': ?task.workspace,
  'place': ?task.place?.toWire(),
  if (task.noAgent) 'noAgent': true,
  'conversation': ?task.conversation,
  if (task.callerKey.isNotEmpty) 'callerKey': task.callerKey,
  'rights': ?task.rights,
  'readLanded': ?task.readLanded,
  'projectServices': ?task.projectServices,
  'run': ?task.run,
  'reports': ?task.reports,
  'credentials': task.credentials,
  'grants': <String, dynamic>{
    for (final each in task.grants.entries)
      each.key: <String, dynamic>{'grantedBy': each.value.grantedBy, 'grantedAt': each.value.grantedAt},
  },
};

/// A forward that only records being taken down.
class _RecordedForward implements HeldForward {
  @override
  bool live = true;

  _RecordedForward(this._onClose);

  final void Function() _onClose;

  @override
  Future<void> close() async {
    live = false;
    _onClose();
  }
}

/// A forge that answers as a scenario says, with nothing on the network.
class FakeForge implements Forge {
  /// Every token a forge was made with, in order.
  final List<String> tokensTried = <String>[];

  /// The token the forge accepts; any other is refused as GitHub refuses one.
  String accepts = 'ghp_accepted';

  /// More tokens it accepts: those of a second entry for the same forge, or a token replaced.
  final Set<String> alsoAccepted = <String>{};

  /// Who the accepted token logs in as.
  String login = 'alice';

  /// What the login reaches.
  List<ForgeRepository> repositoriesHere = <ForgeRepository>[];

  /// The repositories with a `project.yml`, by full name.
  final Set<String> projects = <String>{};

  @override
  String get name => 'GitHub';

  /// Set to make the forge answer who the token is only when the scenario completes it.
  Completer<void>? answersLater;

  @override
  Future<ForgeAccount> whoAmI() async {
    final later = answersLater;
    if (later != null) await later.future;
    if (tokensTried.last != accepts && !alsoAccepted.contains(tokensTried.last)) {
      throw const ForgeRefused(
        'GitHub does not accept this token: it is wrong, expired or revoked. (Bad credentials)',
        status: 401,
      );
    }
    return ForgeAccount(login);
  }

  /// Whether listing the repositories is refused, as a forge whose list cannot be read now.
  bool refuseRepositories = false;

  @override
  Future<List<ForgeRepository>> repositories() async {
    if (refuseRepositories) throw const ForgeRefused('The forge cannot list its repositories now.');
    return List<ForgeRepository>.of(repositoriesHere);
  }

  @override
  Future<bool> hasProjectFile(ForgeRepository repository) async => projects.contains(repository.fullName);

  @override
  Future<ForgeRepository> repository(String fullName) async => repositoriesHere.firstWhere(
    (each) => each.fullName == fullName,
    orElse: () => throw const ForgeRefused('GitHub has nothing there this token can see.', status: 404),
  );

  /// Deploy keys by repository, as the forge holds them.
  final List<String> keyCalls = <String>[];

  final Map<String, List<ForgeDeployKey>> keysOf = <String, List<ForgeDeployKey>>{};
  int _nextKey = 100;

  /// The host key fingerprints the forge publishes for itself: GitHub's own, as `/meta` lists them.
  List<String> publishedHostKeys = <String>[
    'SHA256:+DiY3wvvV6TuJJhbpZisF/zLDA0zPMSvHdkr4UvCOqU',
    'SHA256:p2QAMXNIC1TJYWeIOttrVc98/R1BUFWu3/LiyKgUfQM',
    'SHA256:uNiVztksCsDhcc0u9e8BujQXVUpKZIDTMczCvj3tD2s',
  ];

  @override
  Future<List<String>> hostKeyFingerprints() async => publishedHostKeys;

  /// Each repository's branches, as the forge lists them.
  Map<String, List<String>> branchesOf = <String, List<String>>{};

  @override
  Future<List<String>> branches(String repository) async => branchesOf[repository] ?? const <String>[];

  /// The keys the person signs with, as the forge lists them.
  List<ForgeSigningKey> signing = <ForgeSigningKey>[];

  @override
  Future<List<ForgeSigningKey>> signingKeys(String login) async => signing;

  Future<List<ForgeDeployKey>> deployKeys(String repository) async {
    keyCalls.add('list $repository');
    return List<ForgeDeployKey>.of(keysOf[repository] ?? const <ForgeDeployKey>[]);
  }

  /// The repositories the token may not manage the keys of, though the account may.
  final Set<String> tokenMayNotManageKeysOf = <String>{};

  Future<String?> whyNoKeys(String repository) async {
    keyCalls.add('check $repository');
    return tokenMayNotManageKeysOf.contains(repository) ? 'Resource not accessible by personal access token' : null;
  }

  /// The one token that may add deploy keys, where only one may: the token in use is the last tried.
  String? keysOnlyWith;

  Future<ForgeDeployKey> addDeployKey(
    String repository, {
    required String title,
    required String key,
    required bool readOnly,
  }) async {
    return _addDeployKey(repository, title: title, key: key, readOnly: readOnly, token: tokensTried.lastOrNull);
  }

  Future<ForgeDeployKey> _addDeployKey(
    String repository, {
    required String title,
    required String key,
    required bool readOnly,
    required String? token,
  }) async {
    keyCalls.add('add $repository');
    if (refusesAddingAt.contains(repository)) {
      throw ForgeRefused('GitHub refused a deploy key at $repository: the key is already in use', status: 422);
    }
    if (keysOnlyWith != null && token != keysOnlyWith) {
      throw const ForgeRefused(
        'GitHub refused it: Resource not accessible by personal access token. The token needs '
        '"Administration: Read and write" on the repository.',
        status: 403,
      );
    }
    final made = ForgeDeployKey(id: _nextKey++, title: title, key: key, readOnly: readOnly);
    keysOf.putIfAbsent(repository, () => <ForgeDeployKey>[]).add(made);
    return made;
  }

  Future<void> removeDeployKey(String repository, int id) async {
    keyCalls.add('remove $repository');
    if (refusesRemovingAt.contains(repository)) {
      throw const ForgeRefused('GitHub refused it: Resource not accessible by personal access token', status: 403);
    }
    keysOf[repository]?.removeWhere((each) => each.id == id);
  }

  /// Repositories whose deploy keys the token may not remove.
  final Set<String> refusesRemovingAt = <String>{};

  /// Repositories where adding a deploy key is refused.
  final Set<String> refusesAddingAt = <String>{};
}

/// A working folder that answers as a scenario says, with no git and no agent.
class FakeWorkspace implements ProjectWorkspace {
  @override
  String sshDirectory = '';

  @override
  bool get byKey => false;
  @override
  String get gitAddress => repository.httpsUrl;

  @override
  ForgeRepository repository = const ForgeRepository(
    fullName: '',
    sshUrl: '',
    httpsUrl: '',
    defaultBranch: 'main',
    admin: true,
    push: true,
    private: true,
  );

  /// What the file holds on the forge, or null for none.
  String? onTheForge;

  /// What was written here last.
  String? written;

  /// The keys the agent holds.
  List<SigningKey> agentKeys = <SigningKey>[
    const SigningKey(
      publicKey: 'ssh-ed25519 AAAAperson person@laptop',
      fingerprint: 'SHA256:person',
      comment: 'person@laptop',
    ),
  ];

  /// Every commit pushed: the file, the message and the key it was signed with.
  final List<({String file, String message, String fingerprint})> pushes =
      <({String file, String message, String fingerprint})>[];

  @override
  String get root => '/home/somebody/.local/share/porelo-frontend/projects';

  @override
  String get folder => '$root/${repository.fullName}';

  @override
  String get projectFile => '$folder/project.yml';

  @override
  Future<void> open() async {}

  @override
  Future<String?> read() async => onTheForge;

  @override
  Future<void> write(String text) async => written = text;

  @override
  Future<String> diff() async => '+${(written ?? '').split('\n').first}';

  @override
  Future<List<SigningKey>> signingKeys() async {
    if (agentKeys.isEmpty) {
      throw const WorkspaceRefused('Your ssh agent holds no key. Add one with ssh-add, and it can sign.');
    }
    return agentKeys;
  }

  /// Other files at the repository's root, by name, as they are here.
  final Map<String, String> files = <String, String>{};

  /// Every commit pushed with the files it named.
  final List<({List<String> names, String message, String fingerprint})> commits =
      <({List<String> names, String message, String fingerprint})>[];

  /// Pending work taken in, and merges pushed, by name.
  final List<String> bundlesIn = <String>[];
  final List<({String name, String fingerprint})> merges = <({String name, String fingerprint})>[];

  @override
  Future<String> takeBundle(List<int> bundle, String name) async {
    bundlesIn.add(name);
    return '+  sets: [internal-mirror]';
  }

  @override
  Future<String> mergeAndPush(
    String name,
    String message,
    SigningKey key, {
    required String login,
    required CommitSignatureCheck check,
  }) async {
    await _checked(check, key, login, message);
    merges.add((name: name, fingerprint: key.fingerprint));
    return 'c0ffee9';
  }

  /// Asks [check] about a commit as the real workspace does before it pushes, and goes on only on the fake machine's
  /// own answer: a binding that hands over any other check, or one that fails otherwise, turns the test red here. The
  /// machine's refusal of the signature ends as the real one does, with nothing pushed; nothing else of the real rules
  /// is copied.
  Future<void> _checked(CommitSignatureCheck check, SigningKey key, String login, String message) async {
    final ({String fingerprint, String principal}) said;
    try {
      said = await check(utf8.encode('commit: $message'), <String>['$login namespaces="git" ${key.keyPart}']);
    } on CommitSignatureRefused {
      throw const WorkspaceRefused('The commit is not signed with the chosen key, so nothing was pushed.');
    }
    if (said.principal != FakeBackend.signedHere) {
      throw StateError('the signature check handed to the workspace is not the machine\'s own: it answered $said');
    }
  }

  @override
  Future<String?> readFile(String name) async => files[name];

  @override
  Future<void> writeFile(String name, String text) async => files[name] = text;

  /// The one token a push goes through with, where only one may: refused as GitHub refuses it.
  String? pushesOnlyWith;

  @override
  Future<String> commitAndPush(
    String message,
    SigningKey key, {
    required String login,
    required CommitSignatureCheck check,
    List<String> files = const <String>['project.yml'],
  }) async {
    await _checked(check, key, login, message);
    return _commitAndPush(message, key, login: login, files: files, token: null);
  }

  Future<String> _commitAndPush(
    String message,
    SigningKey key, {
    required String login,
    required List<String> files,
    required String? token,
  }) async {
    if (pushesOnlyWith != null && token != pushesOnlyWith) {
      throw const WorkspaceRefused(
        'The push was refused: the token needs "Contents: Read and write" on the '
        'repository. Give it that right at the forge, or use a token that has it.',
      );
    }
    commits.add((names: files, message: message, fingerprint: key.fingerprint));
    if (files.contains('project.yml')) {
      pushes.add((file: written ?? '', message: message, fingerprint: key.fingerprint));
      onTheForge = written;
    }
    return 'c0ffee${commits.length}';
  }
}

/// Ends the building blocks with the window, as they end with the program: nothing of theirs outlives a test's window.
class _EndsTheBlocks extends StatefulWidget {
  const _EndsTheBlocks(this.blocks, this.child);

  final BlockWindow? blocks;
  final Widget child;

  @override
  State<_EndsTheBlocks> createState() => _EndsTheBlocksState();
}

class _EndsTheBlocksState extends State<_EndsTheBlocks> {
  @override
  void dispose() {
    World.endBlocks(widget.blocks);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// A block without a page or a row, which keeps the projects the window told its blocks are gone.
class _ForgetsRecorded extends FakeBlock {
  _ForgetsRecorded() : super(id: 'forgets-recorded');

  @override
  Future<String?> forgetProject(String machine, String project) {
    World.planningForgot.add(project);
    return super.forgetProject(machine, project);
  }
}

/// The settings as the file keeps them: a write that fails is silent, unless it is asked to be sure.
class _SettingsHere extends MemorySettingsStore implements SurelyWritten {
  @override
  Future<void> write(Map<String, Object?> values) async {
    if (World.settingsRefuse == null) await super.write(values);
  }

  @override
  Future<void> writeSurely(Map<String, Object?> values) async {
    if (World.settingsRefuse case final refusal?) throw FileSystemException(refusal);
    await super.write(values);
  }
}
