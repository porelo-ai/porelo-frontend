import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/client.dart';

import 'fleet_model.dart';
import 'machines.dart';
import 'quiet_after_dispose.dart';
import 'shown_address.dart';
import 'start_form.dart' show StartFormHandlers;
import 'start_work.dart' show CheckoutHere;

/// Where a start goes: the machine and the project, each seen and changed on the form's first step.
///
/// **Nothing is taken for the person but what the start was pressed on, or the only one there is**: what the window
/// looked at earlier is never a choice of theirs.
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
    this.mayChange = true,
  });

  final Machines _machines;
  final bool Function(Machine machine, String project) _takesNoWork;
  final StartFormHandlers Function(StartPlace place, Machine machine) _offeredOn;
  final Future<String?> Function(StartPlace place, Machine machine, String project, CheckoutHere? checkout) _open;
  final void Function(Machine machine) _leave;

  /// Whether the machine and the project are offered to change at all: work continued or started again has both.
  final bool mayChange;

  Machine? _machine;
  String? _project;

  /// Whether the project was taken as the only one there is, which says nothing on a machine with more.
  bool _taken = false;

  /// The machine the work runs on; null until one is chosen.
  Machine? get machine => _machine;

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

  /// What the form offers on the machine chosen; null while there is none.
  StartFormHandlers? get handlers => _handlers;

  /// The machines that answer, of which one is chosen.
  List<Machine> get answering => <Machine>[
    for (final machine in _machines.all)
      if (_machines.watching(machine)?.reachability == Reachability.connected) machine,
  ];

  /// The projects of the machine chosen that work can start in, Default aside: those taken or carried there, except one
  /// its machine waits for the token for.
  List<ProjectOnScreen> get projects {
    final on = _machine;
    if (on == null) return const <ProjectOnScreen>[];
    return <ProjectOnScreen>[
      for (final each in _machines.watching(on)?.projects ?? const <ProjectOnScreen>[])
        if (each.name != defaultProject && (each.canBeActedOn || each.project.carried) && !_takesNoWork(on, each.name))
          each,
    ];
  }

  /// Why the first step waits, or null once both are chosen.
  String? get whyNot => asking != null
      ? 'Wait for the machine to answer.'
      : _machine == null
      ? 'Choose the machine first.'
      : _project == null
      ? 'Choose the project first.'
      : null;

  /// Takes the machine the start was pressed on, [on], or the only one that answers.
  Future<void> begin(Machine? on) async {
    final answer = answering;
    final known = on ?? (answer.length == 1 ? answer.single : null);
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
    _taken = false;
    if (chosen == _project) return;
    problem = await goTo(chosen);
    notifyListeners();
  }

  Future<void> _goOn(Machine on) async {
    final before = _machine;
    final kept = _taken ? null : _project;
    if (before != null) _leave(before);
    _machine = on;
    _project = null;
    _taken = false;
    _handlers = _offeredOn(this, on);
    problem = null;
    asking = 'Asking ${on.name} which projects it has…';
    notifyListeners();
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
    final there = projects;
    if (kept == defaultProject || there.any((each) => each.name == kept)) {
      problem = await goTo(kept!);
    } else if (there.isEmpty) {
      problem = await goTo(defaultProject);
      _taken = true;
    }
    notifyListeners();
  }

  static String _refused(Machine on, Object error) => switch (error) {
    VarlinkException(:final parameters, :final simpleName) =>
      '${on.name} refused it: ${parameters['message'] ?? simpleName}.',
    _ => '${on.name} could not answer: ${saidShown('$error')}',
  };

  /// Opens the form on [name] of the machine chosen; answers why it cannot, or null. [checkout] is the one here that
  /// named the project.
  Future<String?> goTo(String name, {CheckoutHere? checkout}) async {
    final on = _machine;
    if (on == null) return 'No machine is chosen.';
    if (asking != null) return 'The machine is still asked.';
    asking = 'Asking ${on.name} about ${name == defaultProject ? 'the Default project' : name}…';
    problem = null;
    notifyListeners();
    try {
      final why = await _open(this, on, name, checkout);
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
