import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/client.dart';

import 'fleet_model.dart';
import 'machines.dart';
import 'quiet_after_dispose.dart';
import 'shown_address.dart';
import 'start_form.dart' show StartFormHandlers;

/// Where a start goes: the machine and the project, each seen and changed on the form's first step.
///
/// **Nothing is taken for the person but what the start was pressed on, and the machine and the project where there is
/// only one**: what the window looked at earlier is never a choice of theirs.
class StartPlace extends ChangeNotifier with QuietAfterDispose {
  /// Constructor taking the machines watched, the projects that take no work, and the form's part: what it offers on a
  /// machine, opening it on a project, and leaving a machine. [machine] and [project] are what it is open on already.
  StartPlace(
    this._machines, {
    required this._takesNoWork,
    required this._offeredOn,
    required this._open,
    required this._leave,
    this._machine,
    this._project,
    this.opensOnTheRepositories = false,
  });

  final Machines _machines;
  final bool Function(Machine machine, String project) _takesNoWork;
  final StartFormHandlers Function(StartPlace place, Machine machine) _offeredOn;
  final Future<String?> Function(StartPlace place, Machine machine, String project) _open;
  final void Function(Machine machine) _leave;

  /// Whether the form opens past this step, on the repositories: a start the machine refused for them, with its choices.
  final bool opensOnTheRepositories;

  Machine? _machine;
  String? _project;

  /// The machine the work runs on; null until one is chosen.
  Machine? get machine => _machine;

  /// The fleet that watches the machine chosen now, another one once it was connected anew; null where there is none.
  FleetModel? get watched => switch (_machine) {
    final on? when _machines.all.contains(on) => _machines.watching(on),
    _ => null,
  };

  /// Whether this computer's saved guest can be chosen here for an explicit start.
  bool stoppedVm(Machine machine) => _machines.controlsVm(machine) && _machines.stoppedVm(machine);

  /// The project the work is in; null until one is chosen.
  String? get project => _project;

  /// Whether the person chose here, so the form stays on this step and is not left without a question.
  bool chosenHere = false;

  /// What the machine is asked for, in words, or null while it is not.
  String? asking;

  /// Why the last choice did not go through, in words.
  String? problem;

  /// Whether the form is gone: what a machine answers after that opens nothing.
  bool closed = false;

  late StartFormHandlers? _handlers = switch (_machine) {
    final on? => _offeredOn(this, on),
    _ => null,
  };

  // Follows the projects of the machine chosen, whose list can come after the machine was asked.
  VoidCallback? _unfollow;
  FleetModel? _followed;

  // The project taken as the only one on this machine: one the machine refused is not asked for again by itself.
  String? _takenAsOnly;

  void _followProjectsOf(Machine on) {
    _stopFollowing();
    _unfollow = _machines.follow(on, (fleet) {
      if (identical(fleet, _followed)) return;
      _followed?.removeListener(_listChanged);
      _followed = fleet?..addListener(_listChanged);
      _listChanged();
    });
  }

  void _stopFollowing() {
    _unfollow?.call();
    _unfollow = null;
    _followed?.removeListener(_listChanged);
    _followed = null;
  }

  void _listChanged() => unawaited(_takeTheOnlyProject());

  /// Chooses the project where the machine offers exactly one, *Default* counted. One it only carries is left to the
  /// person, since choosing it takes it there.
  Future<void> _takeTheOnlyProject() async {
    final on = _machine;
    if (closed || isDisposed || on == null || asking != null || _project != null) return;
    if (_machines.watching(on)?.reachability != Reachability.connected) return;
    final own = projects;
    if (own.length + (offersDefault ? 1 : 0) != 1 || own.any((each) => !each.canStartWork)) return;
    final only = own.isEmpty ? defaultProject : own.single.name;
    if (only == _takenAsOnly) return;
    _takenAsOnly = only;
    problem = await _goTo(only);
    notifyListeners();
  }

  @override
  void dispose() {
    _stopFollowing();
    super.dispose();
  }

  /// What the form offers on the machine chosen; null while there is none.
  StartFormHandlers? get handlers => _handlers;

  /// The machines that answer, of which one is chosen.
  List<Machine> get answering => <Machine>[
    for (final machine in _machines.all)
      if (_machines.watching(machine)?.reachability == Reachability.connected) machine,
  ];

  /// Every machine work could run on, and whether it answers now: one that does not is shown and cannot be chosen.
  List<({Machine machine, bool answers})> get machines {
    final answer = answering;
    return <({Machine machine, bool answers})>[
      for (final machine in _machines.all)
        if (!machine.serverOnly && !_machines.lacksPorelo(machine))
          (machine: machine, answers: answer.contains(machine)),
    ];
  }

  /// The projects of the machine chosen that work can start in, Default aside: those it can start in or carries, except one
  /// its machine waits for the token for.
  List<ProjectOnScreen> get projects {
    final on = _machine;
    if (on == null) return const <ProjectOnScreen>[];
    return <ProjectOnScreen>[
      for (final each in _machines.watching(on)?.projects ?? const <ProjectOnScreen>[])
        if (each.name != defaultProject && (each.canStartWork || each.project.carried) && !_takesNoWork(on, each.name))
          each,
    ];
  }

  /// Whether Default can be chosen: the form names a repository for it, which a machine takes only with a gate and with
  /// projects of its own, so on any other only one that holds repositories already.
  bool get offersDefault => switch (_machine) {
    final on? => switch (_machines.watching(on)) {
      final fleet? when !fleet.offers(PoreloFunction.gate) || !fleet.offers(PoreloFunction.projects) =>
        fleet.projects.any((each) => each.name == defaultProject && each.canStartWork),
      _ => true,
    },
    _ => true,
  };

  /// Why the first step waits, or null once both are chosen.
  String? get whyNot => asking != null
      ? 'Wait for the machine to answer.'
      : _machine == null
      ? 'Choose the machine first.'
      : _project == null
      ? 'Choose the project first.'
      : null;

  /// Takes the machine the start was pressed on, [on], or the only one there is.
  Future<void> begin(Machine? on) async {
    final every = machines;
    final known = on ?? (every.length == 1 ? every.single.machine : null);
    if (known != null) await _goOn(known);
  }

  /// Chooses the machine, and reads its projects. The project stays where this one has it too.
  Future<void> chooseMachine(Machine chosen) async {
    // One that did not answer is asked again.
    if (asking != null || (chosen == _machine && problem == null)) return;
    chosenHere = true;
    await _goOn(chosen);
  }

  /// Chooses the project among those of the machine, [defaultProject] included.
  Future<void> chooseProject(String chosen) async {
    if (asking != null) return;
    chosenHere = true;
    if (chosen == _project) return;
    problem = await _goTo(chosen);
    notifyListeners();
  }

  Future<void> _goOn(Machine on) async {
    final before = _machine;
    final kept = _project;
    if (before != null) _leave(before);
    _machine = on;
    _project = null;
    _takenAsOnly = null;
    _handlers = _offeredOn(this, on);
    problem = null;
    asking = 'Asking ${on.name} which projects it has…';
    notifyListeners();
    _followProjectsOf(on);
    if (stoppedVm(on)) {
      asking = null;
      return notifyListeners();
    }
    final fleet = _machines.watching(on);
    String? refused;
    try {
      await fleet?.refresh(quietly: true);
    } on Object catch (error) {
      refused = _refused(on, error);
    }
    if (closed) return;
    asking = null;
    if (refused != null) {
      problem = refused;
      return notifyListeners();
    }
    if (fleet?.reachability != Reachability.connected) {
      problem = '${on.name} does not answer now.';
      return notifyListeners();
    }
    if (kept != null && ((kept == defaultProject && offersDefault) || projects.any((each) => each.name == kept))) {
      problem = await _goTo(kept);
    }
    await _takeTheOnlyProject();
    notifyListeners();
  }

  static String _refused(Machine on, Object error) => switch (error) {
    DaemonRefusal(:final parameters, :final name) => '${on.name} refused it: ${parameters['message'] ?? name}.',
    _ => '${on.name} could not answer: ${saidShown('$error')}',
  };

  /// Opens the form on [name] of the machine chosen; answers why it cannot, or null.
  Future<String?> _goTo(String name) async {
    final on = _machine;
    if (on == null) return 'No machine is chosen.';
    if (asking != null) return 'The machine is still asked.';
    asking = 'Asking ${on.name} about ${name == defaultProject ? 'the Default project' : name}…';
    problem = null;
    notifyListeners();
    try {
      final why = await _open(this, on, name);
      if (why == null && !closed) _project = name;
      return why;
    } on Object catch (error) {
      return _refused(on, error);
    } finally {
      asking = null;
      notifyListeners();
    }
  }
}
