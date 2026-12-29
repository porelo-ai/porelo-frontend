import 'dart:async';

import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';

/// Egress follows the requested agent and refuses an ambiguous request, as the machine does.
class EgressMachine implements FleetBackend {
  /// Installed names determine whether an unnamed request is ambiguous.
  List<Agent> installed = <Agent>[
    for (final name in ['agy', 'claude', 'codex', 'omp', 'pi']) egressAgent(name),
  ];

  /// Only tasks the machine still lists can supply an initial choice.
  List<Task> listed = <Task>[];

  /// Without the tasks nobody knows who worked last.
  Object? tasksProblem;

  /// An unavailable list exercises the request without an agent.
  Object? agentsProblem;

  /// A machine refusal must survive the model in words.
  DaemonRefusal? refusal;

  /// Held answers expose selection races without a clock.
  bool hold = false;

  /// A refusal of the sets alone, after the addresses were answered.
  DaemonRefusal? setsRefusal;

  /// Holds the tasks, so a refresh is seen between its agents and its answer.
  Completer<void>? tasksHeld;

  /// What each reading of the agents waits for, in the order they are asked.
  final agentsHeld = <Completer<void>>[];

  /// Requests identify whose answer could be shown.
  final asked = <({String project, String? repository, String? agent})>[];

  /// Each held request ends only when the test releases it.
  final pending = <Completer<void>>[];

  @override
  String get label => 'workstation';

  @override
  Future<AgentsOnTheMachine> agentsOn() async {
    if (agentsHeld.isNotEmpty) await agentsHeld.removeAt(0).future;
    if (agentsProblem case final problem?) throw problem;
    return (agents: installed, failures: const <String, String>{}, shadowed: const <ShadowedAgent>[]);
  }

  @override
  Future<List<Task>> tasks() async {
    await tasksHeld?.future;
    if (tasksProblem case final problem?) throw problem;
    return listed;
  }

  @override
  Future<(List<EgressHost>, List<String>, List<RemovedSetting>)> egressOf(
    String projectFile, {
    String? repository,
    String? agent,
  }) async {
    asked.add((project: projectFile, repository: repository, agent: agent));
    if (hold) {
      final answer = Completer<void>();
      pending.add(answer);
      await answer.future;
    }
    if (refusal case final problem?) throw problem;
    if (agent == null && installed.length > 1) {
      throw const DaemonRefusal('Failed', <String, dynamic>{
        'message': 'Several agents are installed (agy, claude, codex, omp, pi), so --agent is required',
      });
    }
    final chosen = agent ?? (installed.length == 1 ? installed.single.name : null);
    if (chosen == null) {
      throw const DaemonRefusal('Failed', <String, dynamic>{'message': 'No agent is installed'});
    }
    return (
      <EgressHost>[EgressHost(host: '$chosen.example.org', origin: 'agent $chosen')],
      const <String>[],
      const <RemovedSetting>[],
    );
  }

  @override
  Future<(List<EgressSet>, List<String>)> egressSets() async {
    if (setsRefusal case final problem?) throw problem;
    return (const <EgressSet>[], const <String>[]);
  }

  /// Metadata reads finish before a held Egress request reaches the stand-in.
  Future<void> waitForRequests(int count) async {
    for (var turn = 0; turn < 30 && asked.length < count; turn++) {
      await Future<void>.value();
    }
    if (asked.length != count) throw StateError('Expected $count Egress requests, got ${asked.length}');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// An installed name whose display name differs from the name sent to the machine.
Agent egressAgent(String name) =>
    Agent(name: name, label: name.toUpperCase(), binary: name, version: '', from: '', allowedDomains: const <String>[]);

/// A project whose own repository and work repository may name different agents.
Project egressProject({String name = 'default', String? ownAgent, String? repositoryAgent}) => Project(
  name: name,
  securityClass: '',
  file: '/srv/$name/project.yml',
  mirror: '',
  pending: 0,
  tasks: 0,
  running: 0,
  repositories: const <String>['config', 'api'],
  repositoryStates: <Repository>[
    Repository(name: 'api', agent: repositoryAgent),
    Repository(name: 'config', own: true, agent: ownAgent),
  ],
);
