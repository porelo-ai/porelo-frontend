import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/client.dart';

import 'clearing_words.dart';
import 'fleet_backend.dart';
import 'lost_contact.dart';
import 'quiet_after_dispose.dart';

/// Clears a machine or one project through the daemon’s preview and confirmed operation.
class MachineClearing extends ChangeNotifier with QuietAfterDispose {
  /// Constructor taking the machine and what is cleared: [project], or
  /// everything where it is null.
  ///
  /// [tasks] are the machine's as the window lists them now: the dry run names a task and not whether it runs or holds
  /// commits nobody reviewed.
  MachineClearing(this._machine, {required this.machineName, this.project, this.tasks = _none});

  static List<Task> _none() => const [];

  /// The machine's tasks, read when the question is put.
  final List<Task> Function() tasks;

  final FleetBackend _machine;

  /// The machine, as the person calls it.
  final String machineName;

  /// The project cleared, or null for the whole machine.
  final String? project;

  /// What the dry run said would go: shown before anything is done.
  Cleared? preview;

  /// What clearing answered, once it removed anything.
  Cleared? cleared;

  /// Whether a clearing was refused because what it would take changed after it was shown; [preview] shows it anew.
  bool changed = false;

  /// What [preview] says, in words.
  ClearingWords? get words => switch (preview) {
    final shown? => ClearingWords(shown, machineName: machineName, project: project, tasks: tasks()),
    null => null,
  };

  /// What [cleared] says, in words, its tasks called as they were before they went.
  ClearingWords? get clearedWords => switch (cleared) {
    final answer? => ClearingWords(answer, machineName: machineName, project: project, tasks: _tasksBefore),
    null => null,
  };

  List<Task> _tasksBefore = const [];

  /// Additional completion details, when supplied.
  final List<String> done = <String>[];

  /// Why it could not be asked or done, in words.
  String? problem;

  /// Whether something is under way.
  bool busy = false;

  /// Reads the repositories and the daemon’s dry run before clearing.
  Future<void> look() => _doing(() async {
    preview = await _machine.clear(project: project, dryRun: true);
  });

  /// Clears what [preview] shows: with force only where it named what force takes, and never where that changed since.
  Future<void> clearIt() => _doing(() async {
    final shown = preview;
    if (shown == null) return;
    changed = false;
    if (shown.refused) {
      final now = await _machine.clear(project: project, dryRun: true);
      if (!_sameTaken(shown, now)) {
        preview = now;
        changed = true;
        return;
      }
    }
    _tasksBefore = List.of(tasks());
    final answer = await _machine.clear(project: project, force: shown.refused);
    if (answer.refused) {
      preview = await _machine.clear(project: project, dryRun: true);
      changed = true;
      return;
    }
    cleared = answer;
  });

  /// Whether both name the same things and the same reasons for refusing them.
  static bool _sameTaken(Cleared one, Cleared other) {
    Set<String> said(Cleared each) => {
      for (final item in each.items) '${item.kind}\n${item.what}\n${item.status}\n${item.why}',
    };
    return setEquals(said(one), said(other));
  }

  Future<void> _doing(Future<void> Function() action) async {
    busy = true;
    problem = null;
    notifyListeners();
    try {
      await action();
    } on FeatureNotSupported {
      problem = '$machineName cannot be cleared in one step: its Porelo is older than that.';
    } on DaemonRefusal catch (refusal) {
      problem = '$machineName refused it: ${refusal.parameters['message'] ?? refusal.name}.';
    } on Disconnected catch (ex) {
      problem = lostContact(ex, machineName);
    } finally {
      busy = false;
      notifyListeners();
    }
  }
}
