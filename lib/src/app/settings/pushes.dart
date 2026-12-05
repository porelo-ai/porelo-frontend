import '../push_trial.dart' show trialCommandRefused;
import 'link.dart';

/// What the person did last with a task's push: the branch forwarded and the command tried.
class PushSettings {
  /// Keeps the choices, saving through [_link].
  PushSettings(this._link);

  final SettingsLink _link;

  final _forwardedBranches = <(String, String, String, String), String>{};

  /// The last confirmed branch for this machine, project, repository and task.
  String? lastForwardedBranch(String machine, String project, String repository, String task) =>
      _forwardedBranches[(machine, project, repository, task)];

  /// Keeps a branch only after the daemon confirms that this task's push was forwarded.
  Future<void> rememberForwardedBranch(
    String machine,
    String project,
    String repository,
    String task,
    String branch,
  ) async {
    if (!_validForward(machine, project, repository, task, branch)) {
      throw ArgumentError('A machine, project, repository, task and branch must be valid names.');
    }
    _forwardedBranches[(machine, project, repository, task)] = branch;
    await _link.write();
  }

  final _trialCommands = <(String, String), List<String>>{};

  /// The command a person runs in a waiting push's trial container on [machine] for [project], one argument per
  /// element; null where none is kept. Never a shell line: each element is one argument, whatever it holds.
  List<String>? trialCommand(String machine, String project) => _trialCommands[(machine, project)];

  /// Keeps [command] as the trial command for [machine] and [project], or forgets it where it is null or empty.
  Future<void> setTrialCommand(String machine, String project, List<String>? command) async {
    if (!_validTrial(machine, project, command ?? const <String>[])) {
      throw ArgumentError('A machine, project and arguments without a control character are required.');
    }
    if (command == null || command.isEmpty) {
      if (_trialCommands.remove((machine, project)) == null) return;
    } else {
      _trialCommands[(machine, project)] = List<String>.unmodifiable(command);
    }
    _link.notify();
    await _link.write();
  }

  static bool _validTrial(String machine, String project, List<String> command) =>
      [machine, project].every((value) => value.trim().isNotEmpty && !value.contains('\x00')) &&
      command.every((each) => each.isNotEmpty) &&
      // A control character acts on the shell's line as a key, inside quotes too.
      trialCommandRefused(command) == null;

  static bool _validForward(String machine, String project, String repository, String task, String branch) =>
      [machine, project, task, branch].every((value) => value.trim().isNotEmpty && !value.contains('\x00')) &&
      branch.trim() == branch &&
      !repository.contains('\x00');

  /// Reads what an earlier run stored.
  void load(Map<String, Object?> stored) {
    _forwardedBranches.clear();
    final forwards = stored['forwardedBranches'];
    if (forwards is List) {
      for (final value in forwards) {
        if (value
            case {
              'machine': final String machine,
              'project': final String project,
              'repository': final String repository,
              'task': final String task,
              'branch': final String branch,
            }
            when _validForward(machine, project, repository, task, branch)) {
          _forwardedBranches[(machine, project, repository, task)] = branch;
        }
      }
    }
    _trialCommands.clear();
    if (stored['trialCommands'] case final List<dynamic> trials) {
      for (final value in trials) {
        if (value
            case {
              'machine': final String machine,
              'project': final String project,
              'command': final List<dynamic> command,
            }
            when command.isNotEmpty && command.every((each) => each is String)) {
          final words = command.cast<String>();
          if (_validTrial(machine, project, words)) {
            _trialCommands[(machine, project)] = List<String>.unmodifiable(words);
          }
        }
      }
    }
  }

  /// What this part adds to the settings file.
  Map<String, Object?> get known => <String, Object?>{
    'forwardedBranches': [
      for (final MapEntry(key: (machine, project, repository, task), value: branch) in _forwardedBranches.entries)
        {'machine': machine, 'project': project, 'repository': repository, 'task': task, 'branch': branch},
    ],
    'trialCommands': [
      for (final MapEntry(key: (machine, project), value: command) in _trialCommands.entries)
        {'machine': machine, 'project': project, 'command': command},
    ],
  };
}
