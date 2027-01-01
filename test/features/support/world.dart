import 'package:porelo_block/trace.dart';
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

import 'package:crypto/crypto.dart' as crypto;
import 'package:material_ui/material_ui.dart';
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
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/host_keys.dart';
import 'package:porelo_frontend/src/app/installation_run.dart' show StartEntry;
import 'package:porelo_frontend/src/app/machine_setup.dart';
import 'package:porelo_frontend/src/app/egress.dart';
import 'package:porelo_frontend/src/app/agent_inventory.dart';
import 'package:porelo_frontend/src/app/emergency_stop.dart';
import 'package:porelo_frontend/src/app/start_work.dart';
import 'package:porelo_frontend/src/app/project_deletion.dart';
import 'package:porelo_frontend/src/app/pty.dart';
import 'package:porelo_frontend/src/app/run_here.dart' show Ran, RunHere;
import 'package:porelo_frontend/src/app/task_view.dart' show TaskViews;
import 'package:porelo_frontend/src/app/viewer_systems.dart' show LinuxViewer, ViewerSystem;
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
import 'package:porelo_frontend/src/app/lima.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/narrowing.dart';
import 'package:porelo_frontend/src/app/connections.dart';
import 'package:porelo_frontend/src/ui/choice_field.dart';
import 'package:porelo_frontend/src/app/newer_version.dart';
import 'package:porelo_frontend/src/app/where_you_were.dart';
import 'package:porelo_frontend/src/app/wsl.dart' show Wsl;
import 'package:porelo_frontend/src/app/notifications.dart';
import 'package:porelo_frontend/src/app/operations.dart';
import 'package:porelo_frontend/src/app/host_access.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/identity.dart' show IdentityCard, IdentityModel;
import 'package:porelo_frontend/src/app/run_porelo.dart' show runPorelo;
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
import '../../support/going_to.dart';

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

class FakeBackend implements FleetBackend, MakesSignedMerges, ReadsHolds, ReadsStarts, SaysWhatItOffers, GivesFilesOut {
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

  /// Whether it never said what it offers, as a machine that was not reached yet.
  bool neverSaidWhatItOffers = false;

  @override
  ContractCapabilities? get offered => neverSaidWhatItOffers ? null : whatItIs.capabilities;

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

  /// How often it was asked for its agents.
  int agentsAsked = 0;

  /// What it refuses to name its agents with; null where it names them.
  DaemonRefusal? agentsRefusal;

  @override
  Future<AgentsOnTheMachine> agentsOn() async {
    agentsAsked++;
    if (agentsRefusal case final refusal?) throw refusal;
    if (agentsTake > Duration.zero) await Future<void>.delayed(agentsTake);
    return (
      agents: <Agent>[for (final each in theAgentsItHas) _asFound(each)],
      failures: theAgentsItCannotRead,
      shadowed: theAgentsItNeverUses,
    );
  }

  /// What its installed agents hold in files of their own: API keys, and subscription sign-ins of kind `oauth`. Set by
  /// the scenario.
  List<ImportableCredential> theSignInsItsAgentsHold = <ImportableCredential>[];

  /// The API keys alone, as a machine lists them: a subscription sign-in is not taken over, so it is not listed.
  @override
  Future<List<ImportableCredential>> importableCredentials() async => <ImportableCredential>[
    for (final each in theSignInsItsAgentsHold)
      if (each.isApiKey) each,
  ];

  /// [agent] with what it finds of itself: signed in by its own files, where it holds something in them.
  Agent _asFound(Agent agent) {
    final holds = theSignInsItsAgentsHold.where((each) => each.agent == agent.name).firstOrNull;
    if (holds == null) return agent;
    return Agent(
      name: agent.name,
      label: agent.label,
      binary: agent.binary,
      version: agent.version,
      from: agent.from,
      allowedDomains: agent.allowedDomains,
      refusedDomains: agent.refusedDomains,
      artifacts: agent.artifacts,
      commitsAs: agent.commitsAs,
      canLogIn: agent.canLogIn,
      loginArguments: agent.loginArguments,
      loginDocumentation: agent.loginDocumentation,
      loginCommand: agent.loginCommand,
      loginFlow: agent.loginFlow,
      efforts: agent.efforts,
      found: 'SIGNED_IN',
      foundProvider: holds.provider,
    );
  }

  /// Holds [name] of [kind] in its vault, as a daemon does: a provider's credential as the record of its kind, any other
  /// as a plain entry. Every provider that keeps its credential under [name] reads as authenticated from then on.
  void holds(String name, String kind) {
    final store = theStoreIs;
    final provider = theProvidersItHas.providers.where((each) => each.name == name).firstOrNull;
    theStoreIs = VaultState(
      vault: store.vault,
      exists: true,
      credentials: <Credential>[
        for (final entry in store.credentials)
          if (provider != null || entry.name != name) entry,
        if (provider == null) Credential(name: name, type: kind, characters: 40),
      ],
      readable: store.readable,
      records: store.records,
    );
    if (provider != null) {
      theRecords = <CredentialRecord>[
        for (final each in theRecords)
          if (each.id != '$name-$kind') each,
        CredentialRecord(
          id: '$name-$kind',
          instance: CredentialInstance(adapter: name, address: 'https://${provider.upstream}/'),
          holder: CredentialHolder.person,
          kind: kind,
          source: 'VAULT',
          protected: true,
          present: true,
        ),
      ];
    }
    final providers = theProvidersItHas;
    theProvidersItHas = Providers(
      providers: <Provider>[
        for (final each in providers.providers)
          each.name == name
              ? Provider(
                  name: each.name,
                  label: each.label,
                  upstream: each.upstream,
                  dialects: each.dialects,
                  authenticated: true,
                  credentialType: each.credentialType,
                  credentialName: each.credentialName,
                  storeCommand: each.storeCommand,
                )
              : each,
      ],
      readable: providers.readable,
    );
  }

  /// The kinds its vault holds [name] as: of a provider the kinds of its records, of any other name its plain entry's.
  List<String> kindsOf(String name) => theProvidersItHas.providers.any((each) => each.name == name)
      ? <String>[
          for (final each in theRecords)
            if (each.instance.adapter == name && each.source == 'VAULT') each.kind,
        ]
      : <String>[
          for (final entry in theStoreIs.credentials)
            if (entry.name == name) entry.type,
        ];

  /// The kind its vault holds [name] as, null when it holds none.
  String? kindOf(String name) => kindsOf(name).firstOrNull;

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
    if (tasksHeld case final held?) await held.future;
    if (holdsNow != null) _holds.add(holdsNow!);
    return _withStarts(_tasks);
  }

  /// Holds every answer of [tasks] until completed.
  Completer<void>? tasksHeld;

  final _startsWith = Expando<List<RunningStart>>();

  /// The starts this machine lists beside its tasks; null says nothing of them.
  List<RunningStart>? startsNow = const [];

  /// Each stop of a start asked for, by its id.
  final startsStopped = <String>[];

  /// What a stop of a start answers; the start leaves the list where it was stopped.
  StartStopped stopAnswers = const StartStopped('STOPPED');

  List<Task> _withStarts(List<Task> tasks) {
    // A list of its own: each answer has its own starts beside it, as a machine's has.
    final answer = [...tasks];
    _startsWith[answer] = startsNow;
    return answer;
  }

  /// Lists [starts] beside [tasks], or beside the tasks it had, and pushes both.
  void sayStarts(List<RunningStart>? starts, {List<Task>? tasks}) {
    startsNow = starts;
    if (tasks != null) _tasks = tasks;
    _changes.add(_tasks);
  }

  @override
  List<RunningStart>? startsWith(List<Task> tasks) => _startsWith[tasks];

  @override
  Future<StartStopped> stopStart(String id) async {
    startsStopped.add(id);
    if (stopAnswers.stopped) {
      startsNow = [
        for (final each in startsNow ?? const <RunningStart>[])
          if (each.id != id) each,
      ];
    }
    return stopAnswers;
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
    if (pushesOnOpen) yield _withStarts(_tasks);
    yield* _changes.stream.takeWhile((tasks) => !identical(tasks, _watchEnded)).map(_withStarts);
  }

  /// How often [watch] was opened.
  int watchesOpened = 0;

  /// Whether a watch pushes the work there is as soon as it is opened; a daemon may send nothing until it changes.
  bool pushesOnOpen = true;

  /// Stands for the end of every watch open now, never for a list of work.
  final _watchEnded = <Task>[];

  /// Ends every watch open now with a final reply, as a daemon may: a watch opened afterwards runs as before.
  void endWatch() => _changes.add(_watchEnded);

  /// Every review started, as it was asked for.
  final List<({String checkout, String url, String? agent, String? text, bool online})> reviewsStarted =
      <({String checkout, String url, String? agent, String? text, bool online})>[];

  @override
  Stream<StartEvent> startReview({
    required String checkout,
    required String url,
    String? agent,
    String? text,
    bool online = false,
  }) {
    reviewsStarted.add((checkout: checkout, url: url, agent: agent, text: text, online: online));
    launch = StreamController<Object>();
    return launch.stream.map(
      (event) => switch (event) {
        String() => StartLine(event),
        final StartEvent said => said,
        _ => throw StateError('neither a line nor an event: $event'),
      },
    );
  }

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
    bool online = false,
    bool readOnly = false,
    bool allRepositories = false,
    String? conversation,
    String? hostFolder,
    bool insecureAccepted = false,
    String? runtimeNoticeShown,
  }) {
    startedHostFolders.add((folder: hostFolder, accepted: insecureAccepted));
    runtimeNoticesShown.add(runtimeNoticeShown);
    if (runtimeNoticeShown == runtimeNotice?.id) runtimeNotice = null;
    // As a machine does: refused before anything is made.
    if (hostFolder != null && !whatItIs.capabilities.offers('HostDirectory')) {
      return Stream.error(const DaemonRefusal('InvalidParameter', {'parameter': 'hostDirectory'}));
    }
    if (hostFolder != null && !insecureAccepted) {
      return Stream.error(DaemonRefusal('HostDirectoryRefused', {'path': hostFolder, 'reason': 'NOT_ACCEPTED'}));
    }
    if (project != null && !(sources != null && project == defaultProject)) mustBeAProject(project);
    startedSources.add(sources == null ? null : (sources: sources, checkout: newCheckout!));
    launched.add(dryRun);
    startedNow.add(now);
    startedMinutes.add(minutes);
    startedFrom.add(from);
    _onlyOneOf(noGate || allRepositories, repository);
    if (noGate && (readOnly || allRepositories)) throw StateError('noGate beside a task that only reads');
    startedNoGate.add(noGate);
    startedOnline.add(online);
    startedInChat.add(conversation);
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

  /// The folder of the host each start gave its task, and whether the reminder was accepted.
  final List<({String? folder, bool accepted})> startedHostFolders = [];

  /// What is still to be said before the first task under a weaker runtime starts here; a start that names its id
  /// takes it away.
  RuntimeNotice? runtimeNotice;

  /// The notice of a runtime each start says the person read, null where it says none.
  final List<String?> runtimeNoticesShown = [];

  /// Every stop asked for, by task.
  final List<String> stops = <String>[];

  /// The trace each stop was asked for in; null while nobody keeps traces.
  final List<TraceContext?> stopTraces = <TraceContext?>[];

  /// Every view asked to be closed, by task.
  final List<String> closedViews = <String>[];

  @override
  Future<bool> closeView(String task) async {
    closedViews.add(task);
    final open = _tasks.any((each) => each.name == task && (each.viewOpen ?? false));
    viewIs(task, open: false);
    return open;
  }

  /// Says that [task] has a view, and whether it is open, as the machine's own list does.
  void viewIs(String task, {required bool open}) {
    _tasks = [
      for (final each in _tasks)
        each.name == task
            ? Task.from(
                said(contract.Task.fromJson, <String, dynamic>{
                  ...wire(each),
                  'view': {'open': open},
                }),
              )
            : each,
    ];
    _changes.add(_tasks);
  }

  /// Keeps the task listed, stopped: a stop keeps the workspace.
  @override
  Future<Stopped> stopTask(String task) async {
    stops.add(task);
    Trace.run('TaskControl/Stop', () => stopTraces.add(Trace.current), kind: TraceKind.client);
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

  /// The reason every sign-in start **not forced** is refused with, as `SignInRefused`; null while none is. A machine
  /// says `ALREADY_SIGNED_IN` for an API key alone, so an agent that holds a subscription sign-in is not refused by it.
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

  /// Holds every `AgentSignIns` until the scenario completes it; null while it answers at once.
  Completer<void>? signInsHeld;

  @override
  Future<List<AgentSignIn>> agentSignIns() async {
    _mustOffer(PoreloFunction.agents, 'AgentSignIns');
    if (!signsIn) throw const FeatureNotSupported('AgentSignIns');
    signInsAsked++;
    if (signInsHeld case final held?) await held.future;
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
    final subscribed =
        signInRefusedAs == 'ALREADY_SIGNED_IN' &&
        theSignInsItsAgentsHold.any((each) => each.agent == agent && !each.isApiKey);
    if (signInRefusedAs case final reason? when force != true && !subscribed) {
      throw SignInRefused(
        DaemonRefusal('SignInRefused', <String, dynamic>{
          'agent': agent,
          'reason': reason,
          'detail': 'The agent directory on the machine holds an API key of $agent.',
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
              'display': ?each.display,
              'certified': each.certified,
              if (each.certifiedUntil case final until?) 'certifiedUntil': until.toIso8601String(),
              'certificateMeantToEnd': each.certificateMeantToEnd,
              'project': each.project,
              'securityClass': each.securityClass,
              'runtime': ?each.runtime,
              'lacks': ?each.lacks,
              'weaker': each.weaker,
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

  /// The files in every task, by path.
  final Map<String, Uint8List> inTheTask = <String, Uint8List>{};

  /// What the folders of every task hold, by the folder's path; an entry whose name begins with a dot is hidden.
  final Map<String, List<FolderEntry>> foldersInTheTask = <String, List<FolderEntry>>{};

  @override
  Future<FolderListing> filesOf(String task, {String? path, bool hidden = false, int? from, Future<void>? left}) async {
    _standing(task);
    final open = path ?? '/workspace';
    pagesOfATask++;
    final there = foldersInTheTask[open];
    if (there == null) {
      throw FolderRefused(DaemonRefusal('FolderRefused', {'path': open, 'reason': 'NOT_THERE'}));
    }
    final all = [
      for (final each in there)
        if (hidden || !each.name.startsWith('.')) each,
    ];
    final start = from ?? 0;
    return FolderListing(
      path: open,
      home: '/workspace',
      entries: all.skip(start).take(1000).toList(),
      next: start + 1000 < all.length ? start + 1000 : null,
    );
  }

  /// How many pages of a task's folders were asked for.
  int pagesOfATask = 0;

  /// Every part of a file of a task that was asked for.
  final List<({String task, String path, int offset, String? copy})> partsOut =
      <({String task, String path, int offset, String? copy})>[];

  /// Holds a file's first part until it completes.
  Completer<void>? holdTheFirstPart;

  /// Holds every part after the first until it completes.
  Completer<void>? holdTheParts;

  /// Throws in place of the next part, once.
  Object? nextPartFails;

  /// The copies made of files, by their name, and the task and path each is of.
  final Map<String, ({String task, String path, Uint8List whole})> _copiesOut =
      <String, ({String task, String path, Uint8List whole})>{};

  Task _standing(String task) =>
      _tasks.where((each) => each.name == task).firstOrNull ?? (throw DaemonRefusal('NoSuchTask', {'task': task}));

  @override
  Future<FilePart> takeOut(
    String task, {
    required String path,
    required bool accepted,
    required int offset,
    String? copy,
  }) async {
    partsOut.add((task: task, path: path, offset: offset, copy: copy));
    await (copy == null ? holdTheFirstPart : holdTheParts)?.future;
    if (nextPartFails case final fails?) {
      nextPartFails = null;
      throw fails;
    }
    if (!accepted) throw const DaemonRefusal('ReminderNotAccepted', <String, dynamic>{});
    final from = _standing(task);
    final Uint8List whole;
    final String called;
    if (copy == null) {
      final listed = [for (final each in foldersInTheTask.values) ...each]
          .where((each) => each.path == path)
          .firstOrNull;
      if (listed != null && listed.kind != FolderEntryKind.file) {
        throw DaemonRefusal('NotAPlainFile', {'path': path});
      }
      whole = inTheTask[path] ?? (throw DaemonRefusal('NoSuchPath', {'path': path}));
      if (from.takeOutLimit case final limit? when whole.length > limit) {
        throw DaemonRefusal('FileTooLarge', {'bytes': whole.length, 'limit': limit});
      }
      called = 'copy ${_copiesOut.length + 1}';
      _copiesOut[called] = (task: task, path: path, whole: whole);
    } else {
      final kept = _copiesOut[copy];
      if (kept == null || kept.task != task || kept.path != path) {
        throw DaemonRefusal('CopyGone', {'path': path});
      }
      whole = kept.whole;
      called = copy;
    }
    final end = offset + 2 * 1024 * 1024;
    return FilePart(
      copy: called,
      name: path.split('/').last,
      bytes: whole.length,
      sha256: crypto.sha256.convert(whole).toString(),
      offset: offset,
      part: Uint8List.sublistView(whole, offset, end > whole.length ? whole.length : end),
    );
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

  /// Has [file] come into [task] as one its own MCP server fetched.
  void placeFetched(String task, HandedFile file) {
    _withFiles(task, [file]);
    (_handInRecord[task] ??= <HandInEvent>[]).add(HandInEvent(event: 'given', file: file));
  }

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
    hostFolder: task.hostFolder,
    label: task.label,
    display: task.display,
    certified: task.certified,
    certifiedUntil: task.certifiedUntil,
    certificateMeantToEnd: task.certificateMeantToEnd,
    project: task.project,
    securityClass: task.securityClass,
    runtime: task.runtime,
    lacks: task.lacks,
    weaker: task.weaker,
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
    endedBy: task.endedBy,
    helpersEnded: task.helpersEnded,
    run: run ?? task.run,
    handInLimit: limit ?? task.handInLimit,
    takeOutLimit: task.takeOutLimit,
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

  /// The entries of the vault asked to go, by name.
  final removedEntries = <String>[];

  /// Why the machine refuses to delete a secret, or null where it does as asked.
  String? removingFailsWith;

  @override
  Future<void> credentialRemove(String name) async {
    removedEntries.add(name);
    final reason =
        removingFailsWith ??
        (!theStoreIs.readable
            ? 'VAULT_LOCKED'
            : theRecords.any((each) => 'credential/${each.id}' == name)
            ? 'RECORDED'
            : null);
    if (reason != null) {
      throw DaemonRefusal('CredentialRefused', <String, dynamic>{'reason': reason, 'name': name, 'tasks': <String>[]});
    }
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

  /// The pull request each question whether work can start was about, null for work.
  final List<String?> askedReviewOf = <String?>[];

  /// Whether no key certifies an online task here.
  bool noKeyCertifies = false;

  /// What this machine answers of online work on a repository; null for what it says of any other.
  Readiness? ofOnlineWork;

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

  /// Whether the person’s access takes no push over HTTPS, as a token without the right to.
  bool refusesPushOverHttps = false;

  /// How it says so: refused by the forge, or no credential held for it.
  SourceOutcome saysOfPushOverHttps = SourceOutcome.pushRefused;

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

  /// How many `CanStart` nobody waited for any more; one that was held still answers, as an answer under way does.
  int checksEnded = 0;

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
    bool online = false,
    String? from,
    String? reviewOf,
    Future<void>? abandoned,
  }) async {
    if ((sources == null) != (newCheckout == null)) throw StateError('sources and their checkout go together');
    if (sources != null && repository != null) throw StateError('one repository beside several');
    _onlyOneOf(noGate, repository);
    askedNoGate.add(noGate);
    askedOnline.add(online);
    askedFrom.add(from);
    askedAboutSources.add(sources == null ? null : (sources: sources, checkout: newCheckout!));
    unawaited(abandoned?.then((_) => checksEnded++));
    askedReviewOf.add(reviewOf);
    await heldReadiness?.future;
    if (readinessFails case final failure?) throw failure;
    if (online && repository == null) {
      // As Porelo answers it: the choice is judged on a repository of Default alone.
      return const Readiness(
        ready: false,
        outcome: StartOutcome.onlineRefused,
        agent: '',
        provider: '',
        credential: '',
        detail: 'an online start names the repository its work is for',
      );
    }
    if (online && noKeyCertifies) {
      return const Readiness(
        ready: false,
        outcome: StartOutcome.signingKeyMissing,
        agent: '',
        provider: '',
        credential: '',
        detail: 'your SSH agent holds none; run ssh-add /home/rowan/.ssh/id_ed25519',
        addKeyCommand: <String>['ssh-add', '/home/rowan/.ssh/id_ed25519'],
      );
    }
    if (ofOnlineWork case final answer? when online) return answer;
    final answer = await _canStartInOne(
      project: project,
      agent: agent,
      task: task,
      repository: repository,
      credentials: credentials,
      inANewCheckout: sources != null,
      noGate: noGate,
    );
    final target = noGate
        ? null
        : online
        ? _centralOf(repository, task)
        : _targetOf(project, repository, task);
    if (!answer.ready) return answer.goingTo(target);
    if (sources == null) {
      // None of a checkout's subtrees is checked where all of it goes back into the checkout.
      return (target?.intoACheckout ?? false ? answer : _withTheSubtreesOf(repository, answer)).goingTo(
        target,
        notice: runtimeNotice,
      );
    }
    final checks = <SourceCheck>[
      for (final source in sources.take(checksOnly ?? sources.length))
        SourceCheck(
          directory: source.takes,
          address: source.address,
          branch: source.branch,
          outcome:
              sourceOutcomes[source.takes] ??
              (refusesPushOverHttps && source.address.startsWith('https://')
                  ? saysOfPushOverHttps
                  : SourceOutcome.ready),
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

  /// Each question whether a trial can start, as it was asked.
  final List<({String project, String? repository, RunPlace place})> askedTrials =
      <({String project, String? repository, RunPlace place})>[];

  @override
  Future<Readiness> canStartTrial({
    required String project,
    String? repository,
    required RunPlace place,
    Future<void>? abandoned,
  }) async {
    askedTrials.add((project: project, repository: repository, place: place));
    unawaited(abandoned?.then((_) => checksEnded++));
    await heldReadiness?.future;
    if (readinessFails case final failure?) throw failure;
    mustBeAProject(project);
    return nextReadiness ??
        const Readiness(
          ready: true,
          outcome: StartOutcome.ready,
          agent: '',
          provider: '',
          credential: '',
          detail: 'no agent runs',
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
    // As Porelo answers it, last of all: Default holds no repository either, so a start that names none has one to choose.
    if (nextReadiness == null && project == defaultProject && repository == null && !inANewCheckout && !noGate) {
      return Readiness(
        ready: false,
        outcome: StartOutcome.noRepositoryChosen,
        agent: agent ?? 'an-agent',
        provider: 'a-provider',
        credential: 'a-provider',
        detail: "say which repository this task is for. 'default' works in: default",
        agentSource: agent == null ? 'ONLY_ONE' : '',
      );
    }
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

  /// What a build that fails says.
  String theBuildFailsWith = 'STEP 4/6: RUN apt-get install -y git returned 100';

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
      detail: theBuildEndsWith == 'FAILED' ? theBuildFailsWith : '',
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
      // Not authenticated: its vault keeps nothing for it.
      Provider(
        name: 'other-provider',
        label: 'Another Provider',
        upstream: 'api.other.test',
        dialects: <String>['api-key', 'oauth'],
        authenticated: false,
        credentialType: '',
        credentialName: 'other-provider',
        storeCommand: 'porelo vault put other-provider --type oauth',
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

  /// What every import answers in place of what the machine makes of it; null while it does what it is told.
  Imported? theImportAnswers;

  /// What was asked to be imported: the agent, and the provider it was asked for.
  final List<({String? agent, String? provider})> imports = <({String? agent, String? provider})>[];

  /// Whether the next import is refused. Set by the scenario.
  bool importRefused = false;

  @override
  Future<Imported> importCredential({String? agent, String? provider, String? configDirectory}) async {
    imports.add((agent: agent, provider: provider));
    if (importRefused) throw const DaemonRefusal('Failed');
    if (theImportAnswers case final answer?) return answer;
    Imported refused(String outcome, [String detail = '']) =>
        Imported(outcome: outcome, name: '', type: '', length: 0, source: '', detail: detail);
    final named = agent ?? (theAgentsItHas.length == 1 ? theAgentsItHas.single.name : null);
    if (!theAgentsItHas.any((each) => each.name == named)) return refused('NO_SUCH_AGENT');
    var held = theSignInsItsAgentsHold
        .where((each) => each.agent == named && (provider == null || each.provider == provider))
        .firstOrNull;
    // A machine that refused a sign-in for the API key it holds does hold one.
    if (held == null && signInRefusedAs == 'ALREADY_SIGNED_IN') {
      held = ImportableCredential(agent: named!, provider: provider ?? 'a-provider', kind: 'api-key');
    }
    if (held == null) return refused('NOTHING_TO_IMPORT');
    if (!held.isApiKey) return refused('SIGN_IN_INSTEAD', "Sign in with 'porelo vault login $named'.");
    final name = held.provider;
    holds(name, held.kind);
    // Stored, the machine reads the agent signed in from then on.
    if (signInOf.containsKey(named)) signInOf[named!] = AgentSignIn(agent: named, state: 'SIGNED_IN');
    return Imported(
      outcome: 'IMPORTED',
      name: name,
      type: held.kind,
      length: 51,
      source: '/home/somebody/.config/$named/credentials.json',
      detail: '',
    );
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

  /// What is left over on the machine, which a clean-up takes and the check counts.
  Leftovers leftOver = const Leftovers(applied: false);

  /// What a clean-up answers instead of taking what is left over; null where it does as asked.
  Leftovers? cleaningAnswers;

  /// Why the machine does not answer `Prune`, or null where it does.
  Exception? cleaningFails;

  /// Whether each `Prune` asked to remove, in order.
  final cleanUps = <bool>[];

  @override
  Future<Leftovers> prune({bool apply = false}) async {
    cleanUps.add(apply);
    if (cleaningFails case final why?) throw why;
    if (!apply) return leftOver;
    final done =
        cleaningAnswers ??
        Leftovers(applied: true, removes: leftOver.removes, keeps: leftOver.keeps, unchecked: leftOver.unchecked);
    leftOver = Leftovers(applied: false, keeps: leftOver.keeps, unchecked: leftOver.unchecked);
    return done;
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

  /// Holds the answer to `Held` back until it completes, or null.
  Completer<void>? heldAnswers;

  /// Set to be a daemon older than `Held`.
  bool withoutHeld = false;

  /// What happens to messages, as `Talk` streams it.
  final talking = StreamController<TalkEvent>.broadcast();

  @override
  Future<List<HeldMessage>> messagesHeld({String? task}) async {
    _mustOffer(PoreloFunction.messaging, 'Held');
    if (withoutHeld) throw const FeatureNotSupported('Held');
    await heldAnswers?.future;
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

  /// The deploy keys this machine keeps from before, in order, as it answers them.
  final List<MachineDeployKey> deployKeysMade = <MachineDeployKey>[];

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

  /// Where the work of a push or a start goes, by its repository or, with none, its project; set by the scenario in
  /// place of what [_targetOf] works out.
  final Map<String, WorkTarget> theTargets = <String, WorkTarget>{};

  /// Where Porelo says the work of [task] in [repository] of [project] goes: back into the checkout for an entry of
  /// `default` made from one, to each repository for a checkout Porelo made, else to the repository's address. Null in
  /// an offline project.
  WorkTarget? _targetOf(String? project, String? repository, String? task) {
    final its = theProjectsItHas.where((each) => each.name == project).firstOrNull;
    if (its?.securityClass == 'offline') return null;
    if (theTargets[repository ?? project] case final said?) return said;
    final entry = project == defaultProject ? inDefault.where((each) => each.name == repository).firstOrNull : null;
    if (entry != null && entry.source == 'CHECKOUT') {
      return WorkTarget(kind: WorkTarget.checkout, address: entry.upstream, branch: 'porelo/${task ?? '<task>'}');
    }
    final on = _tasks.where((each) => each.project == project && each.task == task);
    if (on.isNotEmpty && on.every((each) => each.checkoutMade != null)) {
      return const WorkTarget(kind: WorkTarget.sources, address: '');
    }
    final upstream = its?.repositoryStates.where((each) => each.name == repository).firstOrNull?.upstream ?? '';
    return WorkTarget(
      kind: WorkTarget.forge,
      address: entry?.upstream ?? (upstream.isEmpty ? 'https://forge.example.org/acme/$project.git' : upstream),
      branch: on.where((each) => each.forgeBranch.isNotEmpty).firstOrNull?.forgeBranch ?? '',
    );
  }

  /// Whether each question whether work can start asked for an online task.
  final List<bool> askedOnline = <bool>[];

  /// The branch each question whether work can start was asked for.
  final askedFrom = <String?>[];

  /// Whether each start asked for an online task.
  final List<bool> startedOnline = <bool>[];

  /// The chat each start named; null where it named none.
  final List<String?> startedInChat = <String?>[];

  /// Where Porelo says the online work of [task] from the checkout entered as [repository] goes: onto the branch the
  /// checkout is on, but never onto the default one.
  WorkTarget _centralOf(String? repository, String? task) {
    final entry = inDefault.firstWhere((each) => each.name == repository && each.source == 'CHECKOUT');
    final read = sources.readings[entry.upstream]!;
    final branch = switch (read.branch) {
      null || 'main' => 'porelo/${task ?? '<task>'}',
      final on => on,
    };
    return WorkTarget(kind: WorkTarget.forge, address: read.central, branch: branch);
  }

  GateState _withTargets(String project, String? repository, GateState gate) => GateState(
    mirror: gate.mirror,
    mode: gate.mode,
    seededFrom: gate.seededFrom,
    pending: <PendingPush>[
      for (final each in gate.pending) each.goingTo(each.target ?? _targetOf(project, repository, each.name)),
    ],
  );

  /// Every checkout entered into `default`, by its folder, each time it was named.
  final List<String> checkoutsEntered = <String>[];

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
  Future<DefaultRepository> addToDefault({String? upstream, String? checkout, String? name}) async {
    if ((upstream == null) == (checkout == null)) throw const DaemonRefusal('InvalidParameter', <String, dynamic>{});
    if (upstream != null) addedToDefault.add(upstream);
    if (checkout != null) {
      if (checkoutRefused case final refusal?) throw refusal;
      checkoutsEntered.add(checkout);
    }
    // A checkout is entered by itself: where it comes from and where approved work goes is its own folder.
    final at = checkout ?? upstream!;
    for (final each in inDefault) {
      if (each.upstream != at) continue;
      _failToKeepAddresses(checkout);
      return each;
    }
    final added = DefaultRepository(
      name: name ?? at.split(RegExp(r'[/:]')).last.replaceAll(RegExp(r'\.git$'), ''),
      upstream: at,
      checkout: checkout ?? '',
      source: checkout == null ? 'REMOTE' : 'CHECKOUT',
      remote: checkout == null ? at : sources.readings[checkout]?.origin ?? '',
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

  /// Pending work handed out as a bundle, and what was asked whether it landed.
  final List<String> bundlesTaken = <String>[];
  final List<({String name, String branch})> landedAsked = <({String name, String branch})>[];

  /// What asking whether a push landed fails with; none where null.
  Object? landedFails;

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
    if (bundleFails case final failure?) throw failure;
    await bundleHeld?.future;
    // It holds what waits under the name now, which a list read earlier may not name any more.
    final bundle = utf8.encode(theGate.pending.where((each) => each.name == name).firstOrNull?.commit ?? '');
    return (bundle: bundle, bytes: bundle.length);
  }

  /// What handing out a bundle fails with, and what holds its answer back; none where null.
  Object? bundleFails;
  Completer<void>? bundleHeld;

  /// The repository and branch this machine merges onto as the person's computer, and the commit that branch stands at.
  String mergeBranch = 'main';
  String mergeBranchAt = 'b' * 40;

  /// What a merge would bring, as this machine reads it from the bundle.
  List<ReviewCommit> mergeCommits = const <ReviewCommit>[];
  List<ReviewFile> mergeFiles = const <ReviewFile>[];
  String mergeDiff = 'diff --git a/project.yml b/project.yml\n+  sets: [internal-mirror]\n';

  /// The keys its ssh agent serves.
  List<MergeKey> mergeKeys = const <MergeKey>[
    MergeKey(type: 'ssh-ed25519', fingerprint: 'SHA256:person', comment: 'person@here', configured: true),
  ];

  /// What preparing and making a merge fail with; none where null.
  Object? prepareFails;
  Object? makeFails;

  /// Whether a merge is pushed although [makeFails] is what its caller hears.
  bool pushesAllTheSame = false;

  /// Holds the answer of a merge back, as a key does that waits to be touched.
  Completer<void>? makeHeld;

  /// Every preparation asked, and every merge asked to be made.
  final List<({String project, String name, String commit, String address})> mergesPrepared =
      <({String project, String name, String commit, String address})>[];
  final List<({String preparation, String commit, String branchCommit, String fingerprint})> mergesAsked =
      <({String preparation, String commit, String branchCommit, String fingerprint})>[];

  /// The commits it merged and pushed, each once however often it was asked.
  final List<String> mergesPushed = <String>[];

  final Map<String, PreparedMerge> _preparations = <String, PreparedMerge>{};

  @override
  Future<PreparedMerge> signedMergePrepare(
    String project,
    String name, {
    required String commit,
    required List<int> bundle,
    required String address,
  }) async {
    _mustOffer(PoreloFunction.gate, 'SignedMergePrepare');
    mergesPrepared.add((project: project, name: name, commit: commit, address: address));
    if (prepareFails case final failure?) throw failure;
    final holds = utf8.decode(bundle);
    if (holds != commit) {
      throw MovedSinceReview(
        DaemonRefusal('MovedSinceReview', <String, dynamic>{'name': name, 'reviewed': commit, 'now': holds}),
      );
    }
    if (mergesPushed.contains(commit)) {
      throw AlreadyUpstream(DaemonRefusal('AlreadyUpstream', <String, dynamic>{'name': name}));
    }
    final prepared = PreparedMerge(
      preparation: 'p${mergesPrepared.length}',
      address: address,
      branch: mergeBranch,
      branchCommit: mergeBranchAt,
      commit: commit,
      commits: mergeCommits,
      files: mergeFiles,
      diff: mergeDiff,
      message: 'Merge $name',
      keys: mergeKeys,
    );
    _preparations[prepared.preparation] = prepared;
    return prepared;
  }

  @override
  Future<({String merge, String branch})> signedMergeMake(PreparedMerge prepared, {required String fingerprint}) async {
    mergesAsked.add((
      preparation: prepared.preparation,
      commit: prepared.commit,
      branchCommit: prepared.branchCommit,
      fingerprint: fingerprint,
    ));
    await makeHeld?.future;
    if (_preparations.remove(prepared.preparation) == null) {
      throw PreparationGone(const DaemonRefusal('PreparationGone'));
    }
    if (prepared.branchCommit != mergeBranchAt) {
      throw BranchMoved(
        DaemonRefusal('BranchMoved', <String, dynamic>{'branch': prepared.branch, 'now': mergeBranchAt}),
      );
    }
    if (makeFails == null || pushesAllTheSame) {
      mergesPushed.add(prepared.commit);
      mergeBranchAt = 'd' * 40;
    }
    if (makeFails case final failure?) throw failure;
    return (merge: mergeBranchAt, branch: prepared.branch);
  }

  @override
  Future<({bool landed, String commit, String detail, String? endUnkept})> landed(
    String project,
    String name, {
    String? repository,
    required String branch,
  }) async {
    landedAsked.add((name: name, branch: branch));
    if (landedFails case final failure?) throw failure;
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

  /// The project's hosts, after the chosen agent's grants in the answer.
  List<EgressHost> theHostsItMayReach = <EgressHost>[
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
    String? agent,
  }) async {
    _mustOffer(PoreloFunction.egress, 'Egress');
    await _answering();
    mustBeAProject(projectFile);
    egressAskedIn.add(repository);
    final project = theProjectsItHas.where((each) => each.name == projectFile).firstOrNull;
    final named = project?.repositoryStates
        .where((each) => each.name == (repository ?? project.ownRepository))
        .firstOrNull
        ?.agent;
    final chosen =
        agent ??
        (named != null && named.isNotEmpty
            ? named
            : theAgentsItHas.length == 1
            ? theAgentsItHas.single.name
            : null);
    if (chosen == null && theAgentsItHas.length > 1) {
      throw DaemonRefusal('Failed', <String, dynamic>{
        'message':
            'Several agents are installed (${theAgentsItHas.map((each) => each.name).join(', ')}), so --agent is required',
      });
    }
    final installed = theAgentsItHas.where((each) => each.name == chosen).firstOrNull;
    if (chosen != null && installed == null) throw const DaemonRefusal('NoSuchAgent');
    return (
      <EgressHost>[
        for (final host in installed?.allowedDomains ?? const <String>[])
          EgressHost(host: host, origin: 'agent $chosen'),
        ...theHostsItMayReach,
        ...?theRepositoryAdds[repository],
      ],
      installed?.refusedDomains ?? theHostsItIsRefused,
      theRepositoryRemoves,
    );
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

  /// Every narrowing asked for, and how it was asked.
  final List<({String task, List<String> domains, Scope scope, bool preview})> narrowings =
      <({String task, List<String> domains, Scope scope, bool preview})>[];

  @override
  Future<Narrowed> narrowTask(String task, List<String> domains, {required Scope scope, bool? dryRun}) async {
    narrowings.add((task: task, domains: domains, scope: scope, preview: dryRun == true));
    return Narrowed.from(
      said(contract.NarrowTaskAnswer.fromJson, <String, dynamic>{
        'outcome': dryRun == true ? 'PREVIEWED' : 'NARROWED',
        'closes': domains,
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
      return _withTargets(projectFile, repository, theGatesIn[repository] ?? theGate);
    }
    if (theGatesIn[repository] case final its?) return _withTargets(projectFile, repository, its);
    return GateState.from(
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
    final push = waiting.where((push) => push.name == name).firstOrNull;
    return PushReview(
      commit: push?.commit,
      // As the machine recorded it with the push, whatever became of its task.
      protection: push?.protection ?? const RecordedProtection(),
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
    final released = _targetOf(projectFile, repository, name)?.intoACheckout ?? false ? null : _release(name, branch);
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
    final target = _targetOf(projectFile, repository, name);
    final intoACheckout = target?.intoACheckout ?? false;
    final made = branch == null && !intoACheckout;
    return ForwardedPush.from(
      said(contract.ApproveAnswer.fromJson, <String, dynamic>{
        'forwarded': made ? '' : name,
        'branch': branch ?? (intoACheckout ? target!.branch : ''),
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
      final (recorded, end) = recording.screen(last);
      final lines = escapes ? recorded : _withoutEscapes(recorded);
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
      return ScreenPage(
        lines: escapes ? page.lines : _withoutEscapes(page.lines),
        offset: page.offset,
        atStart: page.atStart,
      );
    } on BadPosition {
      throw DaemonRefusal('InvalidParameter', {'before': before});
    }
  }

  /// [lines] as the daemon sends them where no escape sequences are asked for: without them, and without the gaps they
  /// moved over.
  static List<String> _withoutEscapes(List<String> lines) => <String>[
    for (final line in lines) line.replaceAll(RegExp('\x1b\\[[0-?]*[ -/]*[@-~]'), ''),
  ];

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

  /// What `known_hosts` holds, as the window asks it.
  static late FakeHostKeys hostKeys;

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

  /// The WSL distribution that is this computer, on a Windows; null for none.
  static String? distribution;

  /// The Lima VMs of a scenario's Mac; null for a computer without Lima, whatever stands on this one.
  static Lima? lima;

  /// What the last line of a command says that is run in another account of a Lima VM, by that account.
  static String Function(String account, List<String> command) inOtherAccount = (_, _) => '';

  /// The WSL of a scenario's Windows computer; null for one in which every listed distribution runs.
  static Wsl? wsl;

  /// Whether [wsl] itself says which distribution is this computer, in place of [distribution].
  static bool looksInWsl = false;

  /// A WSL that lists the distributions of [machines] as running, all of WSL 2, and answers inside none.
  static Wsl _everyDistributionRuns() => Wsl(
    run: (arguments) async {
      final names = [
        for (final each in machines.all)
          if (each.kind == 'wsl') each.distribution,
      ];
      final said = arguments.contains('-v')
          ? ['  NAME  STATE  VERSION', for (final name in names) '  $name  Running  2']
          : names;
      return (code: arguments.first == '-l' ? 0 : 1, printed: utf8.encode(said.join('\n')));
    },
  );

  /// Whether the VM of a machine that is watched says that no daemon serves in it.
  static bool daemonIsMissing = false;

  /// What `porelo` answers in it; the real one where null, which no test reaches.
  static RunHere? poreloHere;

  /// Starts what runs on a machine as root or as its login there; until a test says otherwise nothing can start.
  static StartEntry startAsRoot = _startsNothing;

  static Future<Process> _startsNothing(List<String> command) async =>
      throw ProcessException(command.first, command.sublist(1), 'No test starts a real program as root');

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

  /// Where a person's keys lie, and what running and storing on a machine answers.
  static late FakeMachineSetup setup;

  /// Whether a newer build has been installed underneath.
  static late NewerVersion newerVersion;

  /// The shells somebody has open inside running work.
  static late Sessions sessions;

  /// The views of this window; its viewer is one no computer has, until a scenario gives another.
  static late TaskViews views;

  /// The viewer of this computer in the scenario.
  static ViewerSystem Function() viewerSystem = _noViewer;

  static ViewerSystem _noViewer() => LinuxViewer(environment: const {}, osRelease: () => 'ID=ubuntu\n');

  /// Removing what Porelo built for a project.
  static late ProjectDeletion deleting;

  /// Whether the machine being acted on can run anything.
  static late HostReadiness readiness;

  /// What the machine being acted on can authenticate against.
  static late Authentication authentication;

  /// How a machine connects out.
  static late Connections connections;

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
  static Task aTask(String name, String project, {String mode = '', String since = ''}) =>
      _task(name, project, mode: mode, since: since);

  /// A store nothing can read until its passphrase is given.
  static const lockedStore = VaultState(
    vault: '/home/somebody/.local/share/porelo/vault.bin',
    exists: true,
    credentials: <Credential>[],
    readable: false,
  );

  /// Work in a conversation of its project: a plan's chat where its name begins with `plan-`.
  static Task aConversingTask(String name, String project, String conversation, {bool running = true}) => Task.from(
    said(contract.Task.fromJson, <String, dynamic>{
      ...wire(_task(name, project, running: running)),
      'conversation': conversation,
    }),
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
    String since = '',
    String agent = 'an-agent',
    int waiting = 0,
  }) => Task.from(
    said(contract.Task.fromJson, <String, dynamic>{
      if (since.isNotEmpty) 'since': since,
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
      'takeOutLimit': 64 * 1024 * 1024,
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
              'runtime': ?was.runtime,
              'lacks': ?was.lacks,
              'weaker': was.weaker,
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
    bool poreloInstalled = true,
    String? distribution,
    RunHere? poreloHere,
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
    poreloIsInstalledHere = poreloInstalled;
    World.distribution = distribution;
    World.poreloHere = poreloHere;
    startAsRoot = _startsNothing;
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
      openTerminal: (executable, arguments, {int columns = 80, int rows = 24, bool echo = true}) {
        final terminal = FakeTerminal(<String>[executable, ...arguments]);
        terminals.add(terminal);
        return terminal;
      },
    );
    addTearDown(sessions.dispose);
    viewerSystem = _noViewer;
    views = TaskViews(system: () => viewerSystem());
    addTearDown(views.dispose);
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
      tunnels: FakeTunnels(lima: World.lima),
      hostKeys: hostKeys,
      setup: setup,
      poreloIsInstalledHere: () => World.poreloIsInstalledHere,
      thisComputersDistribution: World.looksInWsl ? null : () async => World.distribution,
      lima: World.lima ?? Lima(isThere: (_) => false),
      wsl: World.wsl ?? _everyDistributionRuns(),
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
          views: views,
          deleting: deleting,
          readiness: readiness,
          authentication: authentication,
          connections: connections,
          settingsDropped: settingsDropped,
          organizationSource: organizationSource ?? organizationAtStart,
          hostConnections: hostConnections,
          hostAccess: composedHostAccess,
          pickAFile: ({String? initialDirectory, String? title}) async => pickedFile,
          pickAFolder: pickAFolder,
          runGitHere: gitHere,
          thisComputer: () => here,
          poreloHere: poreloHere ?? runPorelo,
          startAsRoot: (command) => startAsRoot(command),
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
      tunnels: FakeTunnels(lima: World.lima),
      hostKeys: hostKeys,
      poreloIsInstalledHere: () => World.poreloIsInstalledHere,
      thisComputersDistribution: World.looksInWsl ? null : () async => World.distribution,
      lima: World.lima ?? Lima(isThere: (_) => false),
      wsl: World.wsl ?? _everyDistributionRuns(),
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
          views: views,
          deleting: deleting,
          readiness: readiness,
          authentication: authentication,
          connections: connections,
          pickAFile: ({String? initialDirectory, String? title}) async => pickedFile,
          pickAFolder: pickAFolder,
          runGitHere: gitHere,
          thisComputer: () => here,
          poreloHere: poreloHere ?? runPorelo,
          startAsRoot: (command) => startAsRoot(command),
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
          views: views,
          deleting: deleting,
          readiness: readiness,
          authentication: authentication,
          connections: connections,
          pickAFile: ({String? initialDirectory, String? title}) async => pickedFile,
          pickAFolder: pickAFolder,
          runGitHere: gitHere,
          thisComputer: () => here,
          poreloHere: poreloHere ?? runPorelo,
          startAsRoot: (command) => startAsRoot(command),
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

  /// The address of the pull request [number] at the forge.
  static String pullRequestAt(int number) => 'https://git.example.org/acme/tools/pulls/$number';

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
    await tapInView(tester, 'place-field $id');
    await tapInView(tester, 'place-choice $id $name');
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
    final confirm = find.byKey(const Key('wizard-confirm leave'));
    if (confirm.evaluate().isEmpty) return;
    await tester.tap(confirm);
    await settle(tester);
  }

  /// The drop-down that offers a choice — by the key its entry carries, [id], or by its [words] — or
  /// null when no field on screen offers it.
  static ChoiceField<dynamic>? fieldOffering(WidgetTester tester, {String? id, String? words}) {
    for (final element in find.byWidgetPredicate((widget) => widget is ChoiceField).evaluate()) {
      final field = element.widget as ChoiceField<dynamic>;
      if (field.choices.any((each) => (id != null && each.id == Key(id)) || (words != null && each.label == words))) {
        return field;
      }
    }
    return null;
  }

  /// Chooses [words] — an option of whichever drop-down offers it, or else whatever says it.
  static Future<void> chooseWords(WidgetTester tester, String words) async {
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
    await _choose(tester, field.id, choice.id!);
  }

  /// Chooses the entry [choice] in the drop-down [field]: opened, then the entry pressed. The open
  /// list draws each entry twice — the one shown and the one in the menu — so the last is pressed.
  static Future<void> choose(WidgetTester tester, String field, String choice) =>
      _choose(tester, Key(field), Key(choice));

  static Future<void> _choose(WidgetTester tester, Key field, Key choice) async {
    await tester.ensureVisible(find.byKey(field));
    await tester.pump();
    await tester.tap(find.byKey(field));
    await settle(tester);
    await tester.tap(find.descendant(of: find.byKey(choice).last, matching: find.byType(Text)));
    await settle(tester);
    // A tap in an open menu that lands on its neighbor chooses that one, quietly.
    final chosen = tester.widget<ChoiceField<Object?>>(
      find.ancestor(of: find.byKey(field), matching: find.byWidgetPredicate((each) => each is ChoiceField)),
    );
    expect(chosen.choices.where((each) => each.value == chosen.value).map((each) => each.id), [
      choice,
    ], reason: 'choosing $choice in $field');
  }

  /// Puts a message in [task]'s mailbox that waits for a person, readable in full, and answers it. [sender] is what the
  /// machine recorded of the protection of its own task that wrote it; empty where it says that none did.
  static HeldMessage holdAMessage({
    required String task,
    required String peer,
    required String text,
    required String standing,
    required String reason,
    String direction = 'out',
    String cause = '',
    List<HeldExplanation> explanations = const [],
    Map<String, Object?> sender = const {},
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
      'cause': cause,
      'explanations': [
        for (final each in explanations) {'ruleId': each.ruleId, 'summary': each.summary, 'reason': each.reason},
      ],
    };
    final message = HeldMessage.from(said(contract.HeldMessage.fromJson, {...fields, ...sender}));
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
    final fold = find.byKey(const ValueKey('list-fold project-repositories-not-carried'));
    if (find.byKey(Key('repository $repository')).evaluate().isEmpty && fold.evaluate().isNotEmpty) {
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
    await tester.tap(find.byKey(Key('$what $repository')));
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

  @override
  Future<void> drop(HostKeyCheck check) async {
    written.remove(check.host);
    unknown.add(check.destination);
  }
}

/// Setting up a machine with the real local programs, in a home of its own, while nothing reaches a machine.
class FakeMachineSetup extends MachineSetup {
  FakeMachineSetup(this.home) : super(home: home.path, run: _atOnce);

  @override
  Future<PersonAgentIdentity> identityFromAgent(Future<IdentityCard> Function()? card) async {
    // A window that shows a card takes its key as the real one does; the others are about later steps.
    if (card != null) return super.identityFromAgent(card);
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

  /// Every value stored on a machine: the command, and how long the value was — never the value.
  final List<({List<String> command, int length})> stored = <({List<String> command, int length})>[];

  /// What storing answers, or null for a store that worked.
  String? storingFails;

  @override
  Future<String?> storeOnTheMachine(List<String> command, String value) async {
    stored.add((command: command, length: value.length));
    return storingFails;
  }

  /// Every command run as the work user.
  final List<String> asUserRan = <String>[];

  @override
  Future<ProcessResult> asUser(String alias, String command) async {
    asUserRan.add(command);
    return ProcessResult(0, 0, switch (command) {
      'id -u' => '1001\n',
      'porelo doctor' => 'ready',
      _ => '',
    }, '');
  }
}

class FakeTunnels extends Tunnels {
  /// Constructor taking the Lima of the scenario's Mac.
  FakeTunnels({super.lima});

  /// What ran in a VM over the connection held to its key.
  final ranOverLima = <String>[];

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
  Future<bool> raiseFor(Machine machine, {bool onItsOwn = false}) async {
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

  // Asked over a try's own connection, the VM says what the scenario made of its daemon.
  @override
  Future<bool> daemonIsMissing(Machine machine, {required Tunnel over, String? socket}) async =>
      over is _TrialTunnel ? World.backend.absent != null : World.daemonIsMissing;

  @override
  Future<T> overLima<T>(Machine machine, Future<T> Function(Future<Ran> Function(List<String>)) work) => work(
    // Lima's own account answers as the stand-in for `limactl` does.
    (command) async {
      ranOverLima.add(command.join(' '));
      return command.first == 'sudo'
          ? (code: 0, out: '${World.inOtherAccount(command[6], command.sublist(7))}\n', err: '')
          : await World.lima!.asked(machine.vm, command);
    },
  );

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
  'display': ?task.display,
  'certified': task.certified,
  if (task.certifiedUntil case final until?) 'certifiedUntil': until.toIso8601String(),
  'certificateMeantToEnd': task.certificateMeantToEnd,
  'project': task.project,
  'securityClass': task.securityClass,
  'runtime': ?task.runtime,
  'lacks': ?task.lacks,
  'weaker': task.weaker,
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
  if (task.viewOpen case final open?) 'view': {'open': open},
  'conversation': ?task.conversation,
  if (task.callerKey.isNotEmpty) 'callerKey': task.callerKey,
  'rights': ?task.rights,
  'readLanded': ?task.readLanded,
  'projectServices': ?task.projectServices,
  'run': ?task.run,
  'reports': ?task.reports,
  'takeOutLimit': ?task.takeOutLimit,
  if (task.hostFolder case final folder?) 'hostDirectory': {'path': folder},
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
