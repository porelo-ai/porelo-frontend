import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_host/porelo_host.dart' show PlannedStep;

import 'connections.dart' show onTheMachine;
import 'installation_commands.dart';
import 'machines.dart';
import 'wsl.dart';

/// One line the installation entry prints, as `doc/lines.md` and `doc/installation.md` of porelo-host define them.
sealed class EntryLine {
  const EntryLine();

  /// The line read, or null for one that is no JSON object of version 1, or of a state this window does not know,
  /// which a reader skips.
  static EntryLine? read(String line) {
    final Object? decoded;
    try {
      decoded = jsonDecode(line);
    } on FormatException {
      return null;
    }
    if (decoded is! Map<String, Object?> || decoded['v'] != 1) return null;
    final Map<String, Object?> fields = decoded;
    final state = fields['state'];
    String text(String key) => fields[key] is String ? fields[key]! as String : '';
    return switch (state) {
      // A run's name goes back to the machine as an argument of `follow`: one plain word, or no run at all.
      'run' => RegExp(r'^[A-Za-z0-9._-]{1,64}$').hasMatch(text('run')) ? RunLine(text('run')) : null,
      'plan' => switch (PlannedStep.readMany(decoded['steps'])) {
        final steps? => PlanLine(steps),
        null => null,
      },
      'started' || 'ok' || 'changed' || 'skipped' || 'failed' => StepLine(
        task: text('task'),
        state: state! as String,
        msg: text('msg'),
        text: decoded['text'] is String ? decoded['text']! as String : null,
        seconds: decoded['seconds'] is int ? decoded['seconds']! as int : null,
      ),
      'held' => HeldLine(text('feature'), [
        for (final each in decoded['holders'] is List ? decoded['holders']! as List : const <Object?>[])
          if (each is Map<String, dynamic>) FeatureHolder.from(each),
      ]),
      'unchecked' => UncheckedLine(text('feature'), text('msg')),
      'refused' => RefusedLine(text('msg')),
      'end' => decoded['exit'] is int ? EndLine(decoded['exit']! as int) : null,
      'lost' => const LostLine(),
      'note' => text('msg').trim().isEmpty ? null : NoteLine(text('msg')),
      _ => null,
    };
  }
}

/// The run's name, the first line of an action started with `--detach`.
final class RunLine extends EntryLine {
  /// The line naming [run].
  const RunLine(this.run);

  /// The run, as `follow` takes it.
  final String run;
}

/// The steps an action takes, before any of them runs.
final class PlanLine extends EntryLine {
  /// The line listing [steps].
  const PlanLine(this.steps);

  /// Each described step with its words and usual seconds.
  final List<PlannedStep> steps;
}

/// A task's start or end.
final class StepLine extends EntryLine {
  /// The line of [task] in [state].
  const StepLine({required this.task, required this.state, required this.msg, this.text, this.seconds});

  /// The task's name, as the plan names it.
  final String task;

  /// `started`, `ok`, `changed`, `skipped` or `failed`.
  final String state;

  /// What the task said; on a failure, why.
  final String msg;

  /// A described step's words.
  final String? text;

  /// A described step's usual seconds.
  final int? seconds;
}

/// A feature a removal found held: nothing was removed.
final class HeldLine extends EntryLine {
  /// The line of [feature] and its [holders].
  const HeldLine(this.feature, this.holders);

  /// The feature held.
  final String feature;

  /// Every program that holds it, and why.
  final List<FeatureHolder> holders;
}

/// A feature whose lock could not be checked: nothing was removed.
final class UncheckedLine extends EntryLine {
  /// The line of [feature] saying [msg].
  const UncheckedLine(this.feature, this.msg);

  /// The feature.
  final String feature;

  /// Why it could not be checked.
  final String msg;
}

/// The entry refused the account that ran it: nothing ran.
final class RefusedLine extends EntryLine {
  /// The line saying [msg].
  const RefusedLine(this.msg);

  /// Why.
  final String msg;
}

/// The run's end, with its exit.
final class EndLine extends EntryLine {
  /// The end with [exit].
  const EndLine(this.exit);

  /// The run's own exit code.
  final int exit;
}

/// A run that went with its machine's restart, before its end.
final class LostLine extends EntryLine {
  /// The line.
  const LostLine();
}

/// Something the run says beside its steps, at any point and any number of times; it never changes the outcome.
final class NoteLine extends EntryLine {
  /// The line saying [msg].
  const NoteLine(this.msg);

  /// The words, as the entry wrote them.
  final String msg;
}

/// How the window reaches a machine's installation entry: the account's own runs of `plan` and `follow`, and the
/// action itself as root, under `pkexec` on this computer, `sudo -S` over ssh on a host, and as WSL's root for a
/// distribution.
class EntryWay {
  /// The way to [machine]'s entry, or null where nothing here reaches it.
  static EntryWay? to(Machine machine) {
    if (machine.kind == 'wsl') return EntryWay._(machine, _Kind.wsl);
    if (machine.isThisComputer) return EntryWay._(machine, _Kind.local);
    if (machine.needsATunnel) return EntryWay._(machine, _Kind.host);
    return null;
  }

  EntryWay._(this.machine, this._kind);

  /// The machine reached.
  final Machine machine;
  final _Kind _kind;

  /// Whether the action asks the window for the administrator's password, which goes on its standard input; on this
  /// computer polkit asks it itself, and WSL's root needs none.
  bool get asksPassword => _kind == _Kind.host;

  /// The account's own command listing [action]'s steps; it runs nothing.
  List<String>? plan(InstallationAction action) => _asTheAccount([installationEntry, 'plan', ...action.arguments]);

  /// The account's own command following [run] from its first line to its end.
  List<String>? follow(String run) => _asTheAccount([installationEntry, 'follow', run]);

  /// The command that starts [action] as root, in the background, printing only the line that names its run.
  List<String>? start(InstallationAction action) {
    final entry = [installationEntry, '--detach', ...action.arguments];
    return switch (_kind) {
      _Kind.local => ['pkexec', ...entry],
      // The password comes on standard input with no prompt of sudo's own, which would mix into the lines.
      _Kind.host => onTheMachine(machine, ['sudo', '-S', '-p', '', ...entry], terminal: false),
      _Kind.wsl => ['wsl.exe', '-d', machine.distribution, '-u', 'root', '--exec', ...entry],
    };
  }

  List<String>? _asTheAccount(List<String> command) => switch (_kind) {
    _Kind.local => command,
    _Kind.host => onTheMachine(machine, command, terminal: false),
    _Kind.wsl => Wsl.runIn(machine.distribution, command),
  };
}

enum _Kind { local, host, wsl }

/// Starts a program; injectable, so a run is proven without one.
typedef StartEntry = Future<Process> Function(List<String> command);

/// Where a run of the installation entry has got to.
enum InstallationRunPhase {
  /// Nothing asked yet.
  idle,

  /// Its plan is being read.
  planning,

  /// Its plan is shown, waiting for the person's yes.
  planned,

  /// It runs, or is being followed.
  running,

  /// It ended done.
  done,

  /// A step failed; [InstallationRun.failedStep] names it.
  failed,

  /// A removal found a feature held and removed nothing; [InstallationRun.held] names every holder.
  held,

  /// A lock could not be checked, and nothing was removed.
  unchecked,

  /// The entry refused the account, or what was asked of it; nothing ran.
  refused,

  /// It could not be started or followed, or went with its machine's restart.
  broken,
}

/// One run of a machine's installation entry: its plan first, the person's yes, then the action as root in the
/// background, followed line by line, and followed again after a restart of the window.
///
/// **The password never reaches an argument, a line kept or a log**: polkit asks it on this computer; for a host it is
/// written once to sudo's standard input and dropped.
class InstallationRun extends ChangeNotifier {
  /// A run on [way], started with [start], keeping the run it follows with [keep] (null when it ended).
  InstallationRun(this.way, {StartEntry? start, void Function(String? run)? keep})
    : _start = start ?? ((command) => Process.start(command.first, command.skip(1).toList())),
      _keep = keep ?? ((_) {});

  /// How the machine's entry is reached.
  final EntryWay way;
  final StartEntry _start;
  final void Function(String? run) _keep;

  /// Where it has got to.
  InstallationRunPhase phase = InstallationRunPhase.idle;

  /// The action asked, once its plan was.
  InstallationAction? action;

  /// The steps its plan lists.
  List<PlannedStep> planned = const [];

  /// The run followed, once started.
  String? run;

  /// Each task's latest line, in the order they came.
  final List<StepLine> steps = [];

  /// The failed step's line, for [InstallationRunPhase.failed].
  StepLine? failedStep;

  /// Every holder of every feature found held.
  final List<HeldLine> held = [];

  /// What the run said beside its steps, in its order, shown with its result.
  final List<String> notes = [];

  /// What went wrong, in words, for every phase but done and held.
  String? problem;

  Process? _process;
  bool _disposed = false;

  /// Whether a step is going on that the person waits for.
  bool get busy => phase == InstallationRunPhase.planning || phase == InstallationRunPhase.running;

  /// Reads [asked]'s plan; nothing runs.
  Future<void> plan(InstallationAction asked) async {
    if (_disposed || busy) return;
    final command = way.plan(asked);
    _reset(asked);
    if (command == null) return _broken('Nothing here reaches the installation of ${way.machine.name}.');
    _set(InstallationRunPhase.planning);
    var read = false;
    final result = await _lines(
      command,
      onLine: (line) {
        switch (line) {
          case PlanLine():
            planned = line.steps;
            read = true;
          // The entry refuses a plan it cannot make with a failed line of its own.
          case StepLine(state: 'failed'):
            failedStep = line;
          default:
            break;
        }
      },
    );
    if (_disposed || result == null) return;
    if (_ended(result.code)) return;
    // Nothing runs as root on a plan that was not read: an answer without one is no plan.
    if (!read) return _broken('The installation of ${way.machine.name} gave no plan it could read.');
    _set(InstallationRunPhase.planned);
  }

  /// Leaves a plan the person does not want, or a run's outcome that was read: another change may be asked.
  void drop() {
    if (busy) return;
    action = null;
    planned = const [];
    run = null;
    steps.clear();
    held.clear();
    notes.clear();
    failedStep = null;
    problem = null;
    _set(InstallationRunPhase.idle);
  }

  /// Starts the planned action as root, with [password] for a host, and follows it to its end.
  Future<void> go({String? password}) async {
    final asked = action;
    if (asked == null || phase != InstallationRunPhase.planned) return;
    final command = way.start(asked);
    if (command == null) return _broken('Nothing here reaches the installation of ${way.machine.name}.');
    if (way.asksPassword && (password == null || password.isEmpty)) {
      return _broken('The administrator password of ${way.machine.name} is needed.');
    }
    _set(InstallationRunPhase.running);
    String? named;
    final said = <String>[];
    final result = await _lines(
      command,
      input: way.asksPassword ? '$password\n' : null,
      onLine: (line) {
        switch (line) {
          case RunLine():
            named = line.run;
          // A removal may be refused before it detaches.
          case HeldLine():
            held.add(line);
          case UncheckedLine():
            problem = 'Could not check whether ${featureTitle(line.feature)} is held: ${line.msg}';
          case StepLine(state: 'failed'):
            failedStep = line;
          case NoteLine():
            said.add(line.msg);
          default:
            break;
        }
      },
    );
    if (_disposed || result == null) return;
    if (named == null) {
      if (_ended(result.code)) return;
      return _broken('The installation of ${way.machine.name} named no run.');
    }
    run = named;
    _keep(named);
    await follow(named!, said: said);
  }

  /// Follows [named] from its first line to its end: a run started here, or one a restart of the window left.
  ///
  /// [said] holds the notes the start already gave, kept ahead of the run's own.
  Future<void> follow(String named, {List<String> said = const []}) async {
    final command = way.follow(named);
    if (command == null) return _broken('Nothing here reaches the installation of ${way.machine.name}.');
    run = named;
    steps.clear();
    held.clear();
    notes
      ..clear()
      ..addAll(said);
    failedStep = null;
    _set(InstallationRunPhase.running);
    int? exit;
    var lost = false;
    final result = await _lines(
      command,
      onLine: (line) {
        switch (line) {
          case StepLine():
            steps.removeWhere((each) => each.task == line.task);
            steps.add(line);
            if (line.state == 'failed') failedStep = line;
          case HeldLine():
            held.add(line);
          case UncheckedLine():
            problem = 'Could not check whether ${featureTitle(line.feature)} is held: ${line.msg}';
          case PlanLine():
            planned = line.steps;
          case EndLine():
            exit = line.exit;
          case LostLine():
            lost = true;
          case NoteLine():
            notes.add(line.msg);
          case RunLine() || RefusedLine():
            break;
        }
      },
    );
    if (_disposed || result == null) return;
    if (lost) {
      _keep(null);
      return _broken(
        'The run went with a restart of ${way.machine.name} before it ended. Look at the installation '
        'and start the change again.',
      );
    }
    final ended = exit;
    if (ended == null) {
      // No end line: the run is not known there, or the account may not follow it, or following broke off.
      if (result.code == 64 || result.code == 77) _keep(null);
      if (result.code != 0 && _ended(result.code)) return;
      return _broken(
        'Following the run on ${way.machine.name} stopped before it said how it ended. It may still go on; '
        'read the installation again.',
      );
    }
    // The run ended, however: it is followed no more.
    _keep(null);
    if (_ended(ended)) return;
    _set(InstallationRunPhase.done);
  }

  /// Says [code]'s outcome and answers true, or answers false for a success.
  bool _ended(int code) {
    switch (code) {
      case 0:
        return false;
      case 1:
        problem ??= failedStep == null
            ? 'A step failed.'
            : switch (failedStep!.text) {
                // A described step is named; the entry's own refusal says itself.
                final text? => 'The step "$text" failed: ${failedStep!.msg}',
                null => failedStep!.msg,
              };
        _set(InstallationRunPhase.failed);
      case 75:
        _set(InstallationRunPhase.held);
      case 69:
        problem ??= 'Whether a feature is held could not be checked, so nothing was removed.';
        _set(InstallationRunPhase.unchecked);
      case 77:
        problem ??= 'Only an administrator of ${way.machine.name}, in its group sudo, can change its installation.';
        _set(InstallationRunPhase.refused);
      case 64:
        problem ??= 'The installation of ${way.machine.name} does not know what was asked of it.';
        _set(InstallationRunPhase.refused);
      case 126 || 127 when action != null && phase == InstallationRunPhase.planning:
        problem =
            'The installation of ${way.machine.name} cannot be changed from here: the package '
            'porelo-host-collection is not installed there.';
        _set(InstallationRunPhase.refused);
      default:
        problem ??= 'The installation ended with $code.';
        _set(InstallationRunPhase.broken);
    }
    return true;
  }

  Future<({int code})?> _lines(
    List<String> command, {
    required void Function(EntryLine line) onLine,
    String? input,
  }) async {
    final Process process;
    try {
      process = await _start(command);
    } on ProcessException catch (ex) {
      if (!_disposed) _broken('${command.first} could not be started: ${ex.message}.');
      return null;
    }
    if (_disposed) {
      process.kill();
      return null;
    }
    _process = process;
    final words = StringBuffer();
    // A byte that is no UTF-8 reads as a replacement character, never as an end of the run's lines.
    const decoder = Utf8Decoder(allowMalformed: true);
    final errors = process.stderr.transform(decoder).listen(words.write, onError: (Object _) {});
    final int code;
    try {
      try {
        if (input != null) process.stdin.write(input);
        await process.stdin.close();
      } on Exception {
        // A program that ended before reading its input says why through its exit and standard error.
      }
      try {
        await for (final text in process.stdout.transform(decoder).transform(const LineSplitter())) {
          if (_disposed) break;
          if (EntryLine.read(text) case final line?) {
            if (line is RefusedLine) problem = line.msg;
            onLine(line);
            notifyListeners();
          }
        }
      } on Exception {
        // What could not be read ends the reading; the exit says the rest.
      }
      code = await process.exitCode;
    } finally {
      await errors.cancel();
      _process = null;
    }
    if (_disposed) return null;
    // What the program said on standard error stands for what failed, where no line said it.
    final said = words.toString().trim();
    if (code != 0 && problem == null && said.isNotEmpty) problem = _lastLines(said);
    return (code: code);
  }

  static String _lastLines(String said) {
    final lines = const LineSplitter().convert(said);
    return lines.skip(lines.length > 4 ? lines.length - 4 : 0).join('\n');
  }

  void _reset(InstallationAction asked) {
    action = asked;
    planned = const [];
    run = null;
    steps.clear();
    held.clear();
    notes.clear();
    failedStep = null;
    problem = null;
  }

  /// Says why the run cannot go on, before anything of it ran.
  void cannot(String why) => _broken(why);

  void _broken(String why) {
    problem = why;
    _set(InstallationRunPhase.broken);
  }

  void _set(InstallationRunPhase to) {
    phase = to;
    if (!_disposed) notifyListeners();
  }

  /// Stops reading; a run started as root goes on on its machine, and is followed again when the page comes back.
  @override
  void dispose() {
    _disposed = true;
    _process?.kill();
    super.dispose();
  }
}
