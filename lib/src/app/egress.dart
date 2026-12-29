import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/client.dart';

import 'fleet_backend.dart';
import 'shown_address.dart' show saidShown;
import 'lost_contact.dart';

/// What one project's work may reach, read and shown. Changed only in project.yml in the project's
/// repository (walk 10), never from here.
class Egress extends ChangeNotifier {
  /// Which project this is about.
  Project? project;

  /// Which of its repositories, or null for the project itself — what every repository gets.
  ///
  /// **A repository's grants are added to the project's, never in place of them**, so with one
  /// chosen the list is the project's and the repository's together, each host naming its origin,
  /// and what it adds is in its own block of project.yml.
  String? repository;

  /// Every host its work may reach, in the order the sources granted them. **Never sorted:** the
  /// first grant wins, so the order is what says which source a host came from.
  List<EgressHost> reachable = const <EgressHost>[];

  /// What the repository's `porelo.yml` took away from what the project lets its work reach.
  List<RemovedSetting> removed = const <RemovedSetting>[];

  /// What an agent asks for and is deliberately not given.
  ///
  /// The distinction a dropped packet cannot make: "we said no" and "nobody added it" look
  /// identical to the firewall, and only one of them is somebody's decision.
  List<String> refused = const <String>[];

  /// The sets installed on this machine, and the directories searched, most specific first.
  List<EgressSet> sets = const <EgressSet>[];

  /// Where the sets were found, in search order.
  List<String> locations = const <String>[];

  /// Whether something is being asked for right now.
  bool busy = false;

  /// Whether what [project] may reach has been answered, so an empty list is an answer and not one still asked for.
  bool read = false;

  /// Why it could not be read, in words.
  String? problem;

  /// The agents installed on the machine, where its list could be read.
  List<Agent> agents = const <Agent>[];

  /// Whose grants the answer includes, or null while none is chosen or the list is unavailable.
  String? get agent => agents.any((each) => each.name == _chosenAgent) ? _chosenAgent : null;

  String? _chosenAgent;

  bool _choiceReady = false;

  /// Whose grants the answer on screen includes.
  String? _answeredFor;

  /// Shows the grants of the installed agent chosen by the person.
  Future<void> chooseAgent(String? name) async {
    final backend = _from;
    final project = this.project;
    if (backend == null || project == null || !agents.any((each) => each.name == name)) return;
    _chosenAgent = name;
    _choiceReady = true;
    _clearAnswer();
    await lookAt(backend, project, repository: repository);
  }

  /// Whether [host] is one the chosen repository adds, rather than one every repository gets.
  bool addedByTheRepository(EgressHost host) => repository != null && host.origin == 'repository $repository';

  /// Whether this project can be asked about at all.
  bool get reachableAtAll => project?.canBeActedOn ?? false;

  /// Reads what a project may reach, and what sets are installed.
  Future<void> lookAt(FleetBackend backend, Project project, {String? repository}) async {
    if (_disposed) return;
    if (this.project?.name != project.name || this.repository != repository || !identical(_from, backend)) {
      agents = const <Agent>[];
      _chosenAgent = null;
      _choiceReady = false;
      _clearAnswer();
    }
    final round = ++_round;
    _from = backend;
    this.project = project;
    this.repository = repository;
    if (!project.canBeActedOn) {
      agents = const <Agent>[];
      _clearAnswer();
      busy = false;
      problem =
          '${saidShown(project.name)} is not on this machine, so nothing can be asked '
          'about what it may reach.';
      notifyListeners();
      return;
    }
    await _asking(round, () async {
      final (said: agentsSaid, agents: installedAgents) = await _installedOn(backend);
      if (round != _round) return;
      final seen = <String>{};
      final found = [
        for (final each in installedAgents)
          if (seen.add(each.name)) each,
      ];
      var chosen = _chosenAgent;
      var ready = _choiceReady;
      if (found.length == 1) {
        chosen = found.single.name;
        ready = true;
      } else if (found.isNotEmpty && (!ready || !found.any((each) => each.name == chosen))) {
        final (:known, agent: latest) = await _latestAgent(backend, project.name);
        if (round != _round) return;
        final named = project.repositoryStates
            .where((each) => each.name == (repository ?? project.ownRepository))
            .firstOrNull
            ?.agent;
        chosen = found.any((each) => each.name == latest)
            ? latest
            : found.any((each) => each.name == named)
            ? named
            : found.first.name;
        // Without the tasks the first choice is open still, and is made at the next reading.
        ready = known;
      }
      // Together, so the old answer never stands beside agents it was not read for.
      agents = found;
      _chosenAgent = chosen;
      _choiceReady = ready;
      // An answer stays on screen while it is read again, never under another agent.
      if (agent != _answeredFor) _clearAnswer();
      notifyListeners();
      final List<EgressHost> hosts;
      final List<String> notGiven;
      final List<RemovedSetting> takenAway;
      try {
        (hosts, notGiven, takenAway) = await backend.egressOf(project.name, repository: repository, agent: agent);
      } on DaemonRefusal catch (refusal) {
        // The machine asks for an agent's name it could not give itself, so its own words would mislead.
        if (agentsSaid || refusal.name == 'ProjectRequired') rethrow;
        if (round == _round) {
          problem = '${backend.label} could not say which agents are installed. Refresh asks it again.';
        }
        return;
      }
      if (round != _round) return;
      final (installed, where) = await backend.egressSets();
      if (round != _round) return;
      reachable = hosts;
      refused = notGiven;
      removed = takenAway;
      sets = installed;
      locations = where;
      _answeredFor = agent;
      read = true;
    });
  }

  /// The machine the shown answer was read from, and which read is the newest: an answer to an older one is
  /// for a project, repository, agent or machine no longer shown, and is dropped.
  FleetBackend? _from;
  int _round = 0;

  void _clearAnswer() {
    reachable = const <EgressHost>[];
    refused = const <String>[];
    removed = const <RemovedSetting>[];
    sets = const <EgressSet>[];
    locations = const <String>[];
    read = false;
  }

  Future<({bool said, List<Agent> agents})> _installedOn(FleetBackend backend) async {
    try {
      return (said: true, agents: (await backend.agentsOn()).agents);
    } on DaemonRefusal {
      return (said: false, agents: const <Agent>[]);
    } on FeatureNotSupported {
      return (said: true, agents: const <Agent>[]);
    } on UnreadableAnswer {
      return (said: false, agents: const <Agent>[]);
    }
  }

  Future<({bool known, String? agent})> _latestAgent(FleetBackend backend, String project) async {
    try {
      Task? latest;
      for (final task in await backend.tasks()) {
        final started = task.startedAt;
        if (task.project != project || task.agent.isEmpty || started == null) continue;
        if (latest == null || started.isAfter(latest.startedAt!)) latest = task;
      }
      return (known: true, agent: latest?.agent);
    } on DaemonRefusal {
      return (known: false, agent: null);
    } on FeatureNotSupported {
      return (known: false, agent: null);
    } on UnreadableAnswer {
      return (known: false, agent: null);
    }
  }

  static String _why(DaemonRefusal refusal) => [
    '${refusal.parameters['message'] ?? ''}',
    '${refusal.parameters['detail'] ?? ''}',
    refusal.name,
  ].firstWhere((each) => each.trim().isNotEmpty, orElse: () => 'it gave no reason');

  bool _disposed = false;

  @override
  void dispose() {
    // An answer still on its way finds its round gone.
    _round++;
    _disposed = true;
    super.dispose();
  }

  Future<void> _asking(int round, Future<void> Function() ask) async {
    busy = true;
    problem = null;
    notifyListeners();
    try {
      await ask();
    } on DaemonRefusal catch (refusal) {
      if (round == _round) {
        problem = refusal.name == 'ProjectRequired'
            ? 'No project file was given, and this question takes one.'
            : '${_from!.label} refused it: ${saidShown(_why(refusal))}';
      }
    } on Disconnected catch (ex) {
      if (round == _round) problem = lostContact(ex);
    } on FeatureNotSupported catch (ex) {
      if (round == _round) problem = '$ex';
    } finally {
      if (round == _round) {
        busy = false;
        // An empty or older answer beside a refusal reads as what may be reached now.
        if (problem != null) _clearAnswer();
        notifyListeners();
      }
    }
  }
}
