import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_host/porelo_host.dart' show PlannedStep, readInstant;

import '../wire/limit_factors.dart';
import 'connections.dart' show onTheMachine, quoteForAShell;
import 'installation_commands.dart';
import 'machines.dart';
import 'step_times.dart';
import 'tunnel/ssh_command.dart' show limaRootCommand;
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
      // A run's name goes back to the machine as an argument of `follow`: one plain word, never an option of it.
      'run' => RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$').hasMatch(text('run')) ? _runLine(fields) : null,
      'plan' => switch (PlannedStep.readMany(decoded['steps'])) {
        // A step that does not say whether it sets the machine up makes no plan a person can judge.
        final steps? when steps.every((step) => step.part != null) => PlanLine(steps),
        _ => null,
      },
      'started' || 'ok' || 'changed' || 'skipped' || 'failed' => StepLine(
        task: text('task'),
        state: state! as String,
        msg: text('msg'),
        at: readInstant(decoded['at']),
      ),
      'step' => switch (_results[text('result')]) {
        final result? => StepEndLine(text('task'), result, at: readInstant(decoded['at'])),
        null => null,
      },
      'output' => text('text').trim().isEmpty ? null : OutputLine(text('task'), text('text')),
      'held' => HeldLine(text('feature'), [
        for (final each in decoded['holders'] is List ? decoded['holders']! as List : const <Object?>[])
          if (each is Map<String, dynamic>) _holder(each),
      ]),
      'unneeded' => UnneededLine(
        packages: _strings(decoded, 'packages'),
        groups: _strings(decoded, 'groups'),
        people: _strings(decoded, 'people'),
        msg: text('msg'),
      ),
      'unchecked' => UncheckedLine(text('feature'), text('msg')),
      'refused' => RefusedLine(text('msg')),
      'end' => decoded['exit'] is int ? EndLine(decoded['exit']! as int) : null,
      'lost' => const LostLine(),
      'note' => text('msg').trim().isEmpty ? null : NoteLine(text('msg')),
      _ => null,
    };
  }

  static FeatureHolder _holder(Map<String, dynamic> line) {
    String? text(String key) => switch (line[key]) {
      final String said when said.trim().isNotEmpty => said.trim(),
      _ => null,
    };
    return FeatureHolder(
      holder: text('holder'),
      user: text('user'),
      pid: switch (line['pid']) {
        final num pid => pid.toInt(),
        _ => null,
      },
      since: text('since'),
      why: text('why'),
      comm: text('comm'),
    );
  }

  static List<String> _strings(Map<String, Object?> line, String key) => switch (line[key]) {
    final List<Object?> all => all.whereType<String>().toList(),
    _ => const <String>[],
  };

  static const _results = {'done': RunStepState.done, 'skipped': RunStepState.skipped, 'failed': RunStepState.failed};

  static RunLine _runLine(Map<String, Object?> fields) {
    final action = fields['action'];
    return RunLine(
      fields['run']! as String,
      now: readInstant(fields['now']),
      action: action is List && action.every((each) => each is String) ? action.cast<String>() : null,
    );
  }
}

/// The run's name, the first line of an action started with `--detach`.
final class RunLine extends EntryLine {
  /// The line naming [run].
  const RunLine(this.run, {this.now, this.action});

  /// The run, as `follow` takes it.
  final String run;

  /// The machine's own time when it was asked to follow; null on a start's line.
  final DateTime? now;

  /// The call's arguments, after the entry.
  final List<String>? action;
}

/// The steps an action takes, before any of them runs.
final class PlanLine extends EntryLine {
  /// The line listing [steps].
  const PlanLine(this.steps);

  /// Each described step with its words and usual seconds.
  final List<PlannedStep> steps;
}

/// What no feature would need after a removal, beside its plan: the set-up Porelo added.
final class UnneededLine extends EntryLine {
  /// The line naming each part.
  const UnneededLine({required this.packages, required this.groups, required this.people, required this.msg});

  /// The packages Porelo added that nothing else needs.
  final List<String> packages;

  /// The groups Porelo made.
  final List<String> groups;

  /// The logins Porelo put into them.
  final List<String> people;

  /// The entry's own sentence.
  final String msg;
}

/// A task's start or end.
final class StepLine extends EntryLine {
  /// The line of [task] in [state].
  const StepLine({required this.task, required this.state, required this.msg, this.at});

  /// The task's name, as the plan names it.
  final String task;

  /// `started`, `ok`, `changed`, `skipped` or `failed`.
  final String state;

  /// What the task said; on a failure, why.
  final String msg;

  /// The machine's time of the line.
  final DateTime? at;
}

/// The end of a step of the plan, which its task's own end is not: a task that includes a role ends before its work.
final class StepEndLine extends EntryLine {
  /// The end of the plan's [task] with [result].
  const StepEndLine(this.task, this.result, {this.at});

  /// The task's name, as the plan names it.
  final String task;

  /// How it ended: done, skipped or failed.
  final RunStepState result;

  /// The machine's time of the end.
  final DateTime? at;
}

/// What a step does that is no task of its own, such as one package unpacked.
final class OutputLine extends EntryLine {
  /// The line saying [text] of the plan's [task].
  const OutputLine(this.task, this.text);

  /// The step's task, as the plan names it.
  final String task;

  /// The words.
  final String text;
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
/// action itself as root, under `pkexec` on this computer, `sudo -S` over ssh on a host, `sudo -n` in a Lima VM, whose
/// user needs no password, and as WSL's root for a distribution.
class EntryWay {
  /// The way to [machine]'s entry, or null where nothing here reaches it.
  static EntryWay? to(Machine machine) {
    if (machine.kind == 'wsl') return EntryWay._(machine, _Kind.wsl);
    if (machine.isThisComputer) return EntryWay._(machine, _Kind.local);
    if (machine.isLima) return EntryWay._(machine, _Kind.lima);
    if (machine.needsATunnel) return EntryWay._(machine, _Kind.host);
    return null;
  }

  EntryWay._(this.machine, this._kind);

  /// The machine reached.
  final Machine machine;
  final _Kind _kind;

  /// Whether the action asks the window for the administrator's password, which goes on its standard input; on this
  /// computer polkit asks it itself, and WSL's root and a Lima VM's user need none.
  bool get asksPassword => _kind == _Kind.host && !machine.rootLoginIsRoot;

  /// The account's own command listing [action]'s steps; it runs nothing.
  List<String>? plan(InstallationAction action) => _asTheAccount([installationEntry, 'plan', ...action.arguments]);

  /// The account's own command that says its login and uid on one marked line, so no word of a profile is taken for
  /// them; over ssh it never prompts.
  List<String>? account() => says(r'echo "porelo-account $(id -un) $(id -u)"');

  /// The account's own command that runs [script], which only reads and prints; over ssh it never prompts.
  List<String>? says(String script) {
    if (_kind != _Kind.host && _kind != _Kind.lima) return _asTheAccount(['sh', '-c', script]);
    if (machine.host.startsWith('-')) return null;
    return [
      openSsh('ssh'),
      ...machine.loginSshOptions,
      '-o',
      'BatchMode=yes',
      machine.host,
      'sh -c ${quoteForAShell(script)}',
    ];
  }

  /// The account's own command following [run] from its first line to its end.
  List<String>? follow(String run) => _asTheAccount([installationEntry, 'follow', run]);

  /// The command that starts [action] as root, in the background, printing only the line that names its run.
  List<String>? start(InstallationAction action) {
    final entry = [installationEntry, '--detach', ...action.arguments];
    return switch (_kind) {
      _Kind.local => ['pkexec', ...entry],
      // The password comes on standard input with no prompt of sudo's own, which would mix into the lines.
      _Kind.host => onTheMachine(machine.asRootLogin, [
        if (!machine.rootLoginIsRoot) ...['sudo', '-S', '-p', ''],
        ...entry,
      ], terminal: false),
      _Kind.lima => _asLimasRoot(entry),
      _Kind.wsl => ['wsl.exe', '-d', machine.distribution, '-u', 'root', '--exec', ...entry],
    };
  }

  /// The command that runs [command] as root with nothing asked, in a Lima VM and in a WSL distribution; null on any
  /// other machine, where `sudo` may ask for a password and a person has to be at a terminal.
  List<String>? asRootUnasked(List<String> command) => switch (_kind) {
    _Kind.lima => _asLimasRoot(command),
    _Kind.wsl => ['wsl.exe', '-d', machine.distribution, '-u', 'root', '--exec', ...command],
    _Kind.local || _Kind.host => null,
  };

  // Lima's own account becomes root without a password; another one signed in as may have no sudo at all.
  List<String>? _asLimasRoot(List<String> command) => machine.account.isEmpty
      ? onTheMachine(machine, ['sudo', '-n', ...command], terminal: false)
      : limaRootCommand(machine, command);

  List<String>? _asTheAccount(List<String> command) => switch (_kind) {
    _Kind.local => command,
    _Kind.host || _Kind.lima => onTheMachine(machine, command, terminal: false),
    _Kind.wsl => Wsl.runIn(machine.distribution, command),
  };
}

enum _Kind { local, host, lima, wsl }

/// Starts a program; injectable, so a run is proven without one.
typedef StartEntry = Future<Process> Function(List<String> command);

/// Where a run of the installation entry has got to.
enum InstallationRunPhase {
  /// Nothing asked yet.
  idle,

  /// Its plan is being read.
  planning,

  /// Its plan came with a set-up nothing needs afterwards, waiting for the person's answer whether it goes too.
  asking,

  /// Its plan is shown, waiting for the person's yes.
  planned,

  /// It runs, or is being followed.
  running,

  /// It ended done.
  done,

  /// A step failed, or the entry itself said why it would not go on.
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

/// Where one step of a run's plan stands.
enum RunStepState {
  /// Not started.
  toCome,

  /// Started, and its end not said while the run goes on.
  running,

  /// Ended done.
  done,

  /// Left out, as nothing was to do.
  skipped,

  /// Ended failed; [RunStep.failure] says why.
  failed,

  /// Started, and nobody said how it ended before the run ended or was lost sight of.
  unfinished,
}

/// One task inside a step, or one line of what the step does.
class RunStepPart {
  RunStepPart._(this.text, this.state, {this.isTask = true});

  /// Its name, or the line.
  final String text;

  /// Whether it is a task with a start and an end, not a line of output.
  final bool isTask;

  /// Where a task stands; a line of output is done as it comes.
  RunStepState state;
}

/// One step of a run's plan, with what the run said of it.
class RunStep {
  RunStep._(this.planned);

  /// The step as the plan lists it.
  final PlannedStep planned;

  /// Where it stands.
  RunStepState state = RunStepState.toCome;

  /// When it started and ended, by the machine's clock.
  DateTime? startedAt, endedAt;

  /// Why it failed.
  String? failure;

  /// Its inner tasks and what it said, in order.
  final parts = <RunStepPart>[];

  /// The seconds an ended step took; null where either time is not known.
  int? get took => switch ((startedAt, endedAt)) {
    (final from?, final to?) => to.difference(from).inSeconds.clamp(0, 1 << 31),
    _ => null,
  };

  void _take(StepLine line) {
    if (line.state == 'failed') failure = line.msg;
    // The step's own task starts and ends with the step, or ends before its role's work.
    if (line.task == planned.task) return;
    final state = switch (line.state) {
      'started' => RunStepState.running,
      'skipped' => RunStepState.skipped,
      'failed' => RunStepState.failed,
      _ => RunStepState.done,
    };
    final open = parts.where((part) => part.text == line.task && part.state == RunStepState.running).lastOrNull;
    if (open == null || state == RunStepState.running) {
      parts.add(RunStepPart._(line.task, state));
    } else {
      open.state = state;
    }
  }

  void _end(RunStepState to, DateTime? at) {
    state = to;
    endedAt = at;
    // A failure its own step got over is none.
    if (to != RunStepState.failed) failure = null;
    for (final part in parts) {
      if (part.state == RunStepState.running) part.state = RunStepState.unfinished;
    }
  }
}

/// One run of a machine's installation entry: its plan first, the person's yes, then the action as root in the
/// background, followed line by line, and followed again after a restart of the window.
///
/// **The password never reaches an argument, a line kept or a log**: polkit asks it on this computer; for a host it is
/// written once to sudo's standard input and dropped.
class InstallationRun extends ChangeNotifier {
  /// A run on [way], started with [start], keeping the run it follows with [keep] (null when it ended).
  InstallationRun(this.way, {StartEntry? start, void Function(String? run)? keep, DateTime Function()? now})
    : _start = start ?? ((command) => Process.start(command.first, command.skip(1).toList())),
      _keep = keep ?? ((_) {}),
      _now = now ?? DateTime.now;

  /// How the machine's entry is reached.
  final EntryWay way;
  final StartEntry _start;
  final void Function(String? run) _keep;
  final DateTime Function() _now;

  /// Where it has got to.
  InstallationRunPhase phase = InstallationRunPhase.idle;

  /// The action asked, once its plan was.
  InstallationAction? action;

  /// The steps its plan lists.
  List<PlannedStep> planned = const [];

  /// What nothing needs after the planned removal, while the person is asked about it.
  UnneededLine? unneeded;

  /// The machine's own login, once it was read for an install.
  String? person;

  /// The installation's kind the change was asked on, which a set-up question needs.
  InstallationKind? _kind;

  /// Whether the plan sets the machine up, or takes its set-up out.
  bool get touchesSetup => planned.any((step) => step.part == 'setup');

  /// The run followed, once started.
  String? run;

  /// The plan's steps as the run stands, in the plan's order, before, during and after it.
  List<RunStep> steps = const [];

  /// The call followed, as the machine names it, once its run line was read.
  List<String>? _called;

  /// How far the machine's clock is ahead of this one's; null where the machine did not say its time.
  Duration? _ahead;

  /// A failed line the entry said outside every step.
  String? _refusal;

  /// What the last command said on standard error, which may be no more than ssh's banner: said only where no line of
  /// the entry says why.
  String? _aside;

  /// What is being changed, in words; null before it is known.
  String? get title => switch (_called ?? action?.arguments) {
    final call? => callTitle(call, parts: planned.map((step) => step.part)),
    null => null,
  };

  /// The step that runs now.
  RunStep? get runningStep => steps.where((step) => step.state == RunStepState.running).lastOrNull;

  /// How long [step] has run, by the machine's clock; null where a time is missing, never two clocks mixed.
  int? secondsRunning(RunStep step) => switch ((step.startedAt, _ahead)) {
    (final from?, final ahead?) when step.state == RunStepState.running =>
      _now().add(ahead).difference(from).inSeconds.clamp(0, 1 << 31),
    _ => null,
  };

  /// What is left of the run, in words; null where it cannot be told.
  String? get timeLeft {
    final current = runningStep;
    final ahead = steps.where((step) => step.state == RunStepState.toCome).toList();
    if (phase != InstallationRunPhase.running || current == null && ahead.isEmpty) return null;
    final after = timeAhead(ahead.map((step) => step.planned.seconds));
    if (current == null) return timeLeftWords(after, overdue: false);
    final running = secondsRunning(current);
    if (running == null) return null;
    final usual = current.planned.seconds;
    if (overrunWords(running: running, usual: usual) != null) return timeLeftWords(after, overdue: true);
    final left = stepTimeLeft(running: running, usual: usual);
    return timeLeftWords(left == null || after == null ? null : left + after, overdue: false);
  }

  /// Every holder of every feature found held.
  final List<HeldLine> held = [];

  /// What the run said beside its steps, in its order, shown with its result.
  final List<String> notes = [];

  /// What went wrong, in words, for every phase but done and held.
  String? problem;

  Process? _process;

  /// Ends the reading of [_process].
  void Function()? _leave;
  bool _disposed = false;

  /// Whether a step is going on that the person waits for.
  bool get busy => phase == InstallationRunPhase.planning || phase == InstallationRunPhase.running;

  /// Whether the run was lost sight of and may still go on as root on its machine.
  bool get mayGoOn => phase == InstallationRunPhase.broken && _held;

  /// Whether the run is kept to be followed again: its end was not read.
  bool _held = false;

  void _hold(String? run) {
    _held = run != null;
    _keep(run);
  }

  /// Leaves a run that may still go on: it is followed no more, and another change may be asked.
  void leave() {
    if (_disposed || !mayGoOn) return;
    _hold(null);
    drop();
  }

  /// Reads [asked]'s plan on an installation of [kind]; nothing runs. An install names the machine's own login, but on
  /// a host, which refuses one.
  ///
  /// Nothing is replaced: a change being read, asked about or planned is left with [drop] first, and a run that may
  /// still go on with [leave].
  Future<void> plan(InstallationAction asked, {required InstallationKind kind}) async {
    if (_disposed || busy || mayGoOn) return;
    if (phase == InstallationRunPhase.asking || phase == InstallationRunPhase.planned) return;
    _kind = kind;
    if (asked is InstallFeature && kind != InstallationKind.host) {
      final account = way.account();
      _reset(asked);
      if (account == null) return _broken('Nothing here reaches the installation of ${way.machine.name}.');
      _set(InstallationRunPhase.planning);
      final login = await _readPerson(account);
      if (login == null) return;
      person = login;
      return _plan(InstallFeature(asked.feature, person: login));
    }
    await _plan(asked);
  }

  /// Answers whether the set-up nothing needs any more goes too: its plan is read anew with it, or stays as it is.
  Future<void> answer({required bool setupToo}) async {
    final asked = action;
    if (phase != InstallationRunPhase.asking || asked is! RemoveFeature) return;
    if (setupToo) {
      return _plan(RemoveFeature(asked.feature, unsafeConfirmed: asked.unsafeConfirmed, withSetup: true));
    }
    unneeded = null;
    _set(InstallationRunPhase.planned);
  }

  /// The login [command] reads on the machine, or null after saying why it cannot be the person's.
  Future<String?> _readPerson(List<String> command) async {
    final name = way.machine.name;
    final out = StringBuffer();
    final errors = StringBuffer();
    int? code;
    try {
      final process = await _start(command);
      code = await _read(
        process,
        onLine: out.writeln,
        onError: errors.write,
        within: machineWait(const Duration(seconds: 20), machine: name),
      );
    } on ProcessException catch (ex) {
      errors.write(ex.message);
    }
    if (_disposed) return null;
    final said = RegExp(r'^porelo-account (\S+) (\d{1,10})\r?$', multiLine: true).firstMatch('$out');
    if (code != 0 || said == null) {
      final why = '$errors'.trim();
      _broken('Which login works on $name could not be read.${why.isEmpty ? '' : ' ${_lastLines(why)}'}');
      return null;
    }
    final login = said[1]!;
    final uid = int.parse(said[2]!);
    if (uid < 1000 || plainLogin(login) == null) {
      problem =
          'The login on $name is $login, with uid $uid. An installation is made for a person\'s own login, with a '
          'plain name and a uid of 1000 or more, so nothing was asked of it.';
      _set(InstallationRunPhase.refused);
      return null;
    }
    return login;
  }

  Future<void> _plan(InstallationAction asked) async {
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
            _plannedAs(line.steps);
            read = true;
          case UnneededLine():
            unneeded = line;
          case NoteLine():
            notes.add(line.msg);
          // The entry refuses a plan it cannot make with a failed line of its own.
          case StepLine(state: 'failed'):
            _refusal = line.msg;
          default:
            break;
        }
      },
    );
    if (_disposed || result == null) return;
    if (_ended(result.code)) return;
    // Nothing runs as root on a plan that was not read: an answer without one is no plan.
    if (!read) return _broken('The installation of ${way.machine.name} gave no plan it could read.');
    // A host's set-up goes only with the host, and neither the filter nor gVisor ever needed one.
    final asks =
        asked is RemoveFeature &&
        !asked.withSetup &&
        !const {'filter', 'gvisor'}.contains(asked.feature) &&
        _kind != InstallationKind.host;
    if (!asks) unneeded = null;
    _set(unneeded == null ? InstallationRunPhase.planned : InstallationRunPhase.asking);
  }

  /// Leaves a plan the person does not want, or a run's outcome that was read: another change may be asked.
  void drop() {
    if (busy || mayGoOn) return;
    action = null;
    planned = const [];
    unneeded = null;
    run = null;
    steps = const [];
    _called = null;
    _ahead = null;
    held.clear();
    notes.clear();
    _refusal = null;
    problem = null;
    _set(InstallationRunPhase.idle);
  }

  /// Starts the planned action as root, with [password] for a host, and follows it to its end; false where nothing was
  /// started.
  Future<bool> go({String? password}) async {
    final asked = action;
    if (asked == null || phase != InstallationRunPhase.planned) return false;
    final command = way.start(asked);
    if (command == null) {
      _broken('Nothing here reaches the installation of ${way.machine.name}.');
      return false;
    }
    if (way.asksPassword && (password == null || password.isEmpty)) {
      _broken('The administrator password of ${way.machine.name} is needed.');
      return false;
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
            _refusal = line.msg;
          case NoteLine():
            said.add(line.msg);
          default:
            break;
        }
      },
    );
    if (_disposed || result == null) return false;
    if (named == null) {
      if (!_ended(result.code)) _broken('The installation of ${way.machine.name} named no run.');
      return true;
    }
    run = named;
    _hold(named);
    await follow(named!, said: said);
    return true;
  }

  /// Follows [named] from its first line to its end: a run started here, or one a restart of the window left.
  ///
  /// [said] holds the notes the start already gave, kept ahead of the run's own.
  Future<void> follow(String named, {List<String> said = const []}) async {
    if (_disposed) return;
    _held = true;
    if (run != named) {
      // What was asked before is another change than the one followed.
      action = null;
      planned = const [];
      _called = null;
    }
    final command = way.follow(named);
    if (command == null) return _broken('Nothing here reaches the installation of ${way.machine.name}.');
    run = named;
    _plannedAs(planned);
    held.clear();
    problem = null;
    _ahead = null;
    notes
      ..clear()
      ..addAll(said);
    _refusal = null;
    _set(InstallationRunPhase.running);
    int? exit;
    var lost = false;
    var found = false;
    final result = await _lines(
      command,
      onLine: (line) {
        switch (line) {
          case StepLine():
            _take(line);
          case StepEndLine():
            steps.where((step) => step.planned.task == line.task).firstOrNull?._end(line.result, line.at);
          case OutputLine():
            // It may come just after its step ended, or once the next one runs.
            (steps.where((step) => step.planned.task == line.task).firstOrNull ?? runningStep)?.parts.add(
              RunStepPart._(line.text, RunStepState.done, isTask: false),
            );
          case RunLine():
            found = true;
            _called = line.action ?? _called;
            if (line.now case final there?) _ahead = there.difference(_now());
          case HeldLine():
            held.add(line);
          case UncheckedLine():
            problem = 'Could not check whether ${featureTitle(line.feature)} is held: ${line.msg}';
          case PlanLine():
            _plannedAs(line.steps);
          case EndLine():
            exit = line.exit;
          case LostLine():
            lost = true;
          case NoteLine():
            notes.add(line.msg);
          case RefusedLine() || UnneededLine():
            break;
        }
      },
    );
    if (_disposed || result == null) return;
    if (lost) {
      _hold(null);
      return _broken(
        'The run went with a restart of ${way.machine.name} before it ended. Look at the installation '
        'and start the change again.',
      );
    }
    final ended = exit;
    if (ended == null) {
      // No end line: the run is not known there, or the account may not follow it, or following broke off.
      if (result.code == 64 || result.code == 77) {
        _hold(null);
        _ended(result.code);
        return;
      }
      // Refused in the entry's own words before any line of the run: it has no such run, and never will.
      if (!found && _refusal != null) {
        _hold(null);
        _ended(1);
        return;
      }
      final why = _refusal ?? problem ?? _aside;
      return _broken(
        'Following the run on ${way.machine.name} stopped before it said how it ended. It may still go on; '
        'read the installation again.${why == null ? '' : ' $why'}',
      );
    }
    // The run ended, however: it is followed no more.
    _hold(null);
    // A step that failed is never done, whatever the exit says.
    final failed = steps.any((step) => step.state == RunStepState.failed || step.failure != null);
    if (_ended(ended == 0 && failed ? 1 : ended)) return;
    _set(InstallationRunPhase.done);
  }

  /// Says [code]'s outcome and answers true, or answers false for a success.
  bool _ended(int code) {
    switch (code) {
      case 0:
        return false;
      case 1:
        // Sudo itself refused, before the first step: its words help nobody who does not know the machine's login.
        if (steps.every((step) => step.state == RunStepState.toCome) && (_aside?.contains('sudo') ?? false)) {
          final helps = way.machine.howItsLoginIsNamed;
          if (helps.isNotEmpty) {
            problem ??= 'The password was not taken, or your account on ${way.machine.name} may not use sudo. $helps';
          }
        }
        // The step that was going when the run failed is the one that failed, also where its own end was not said.
        if (runningStep case final step? when step.failure != null) step._end(RunStepState.failed, null);
        final failed = steps.where((step) => step.state == RunStepState.failed).lastOrNull;
        problem ??= failed == null
            ? _refusal ?? _aside ?? 'A step failed.'
            : 'The step "${failed.planned.text}" failed${failed.failure?.trim().isNotEmpty ?? false ? ': ${failed.failure}' : '.'}';
        _set(InstallationRunPhase.failed);
      case 75:
        _set(InstallationRunPhase.held);
      case 69:
        problem ??= _aside ?? 'Whether a feature is held could not be checked, so nothing was removed.';
        _set(InstallationRunPhase.unchecked);
      case 77:
        problem ??=
            _aside ??
            [
              'Only an administrator of ${way.machine.name}, in its group sudo, can change its installation.',
              way.machine.howItsLoginIsNamed,
            ].join(' ').trim();
        _set(InstallationRunPhase.refused);
      case 64:
        problem ??= _aside ?? 'The installation of ${way.machine.name} does not know what was asked of it.';
        _set(InstallationRunPhase.refused);
      case 126 || 127 when action != null && phase == InstallationRunPhase.planning:
        problem =
            'Porelo\'s installation on ${way.machine.name} is incomplete: what changes its features is missing '
            'there. Install Porelo there again.';
        _set(InstallationRunPhase.refused);
      default:
        problem ??= _aside ?? 'The installation ended with $code.';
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
      if (_disposed) return null;
      // On this computer no shell stands between, which would say 126 or 127 of an entry that is not there.
      if (command.first == installationEntry && phase == InstallationRunPhase.planning) {
        _ended(127);
      } else {
        _broken('${command.first} could not be started: ${ex.message}.');
      }
      return null;
    }
    final words = StringBuffer();
    final code = await _read(
      process,
      input: input,
      onError: words.write,
      onLine: (text) {
        if (EntryLine.read(text) case final line?) {
          if (line is RefusedLine) problem = line.msg;
          onLine(line);
          if (!_disposed) notifyListeners();
        }
      },
    );
    if (_disposed || code == null) return null;
    final said = words.toString().trim();
    _aside = code != 0 && said.isNotEmpty ? _lastLines(said) : null;
    return (code: code);
  }

  /// Reads [process] until it ended, and gives its exit; null once this run is disposed of.
  ///
  /// A child such as ssh's master can hold the pipes open long after the program ended, so what is still in them is
  /// waited for only shortly. One that does not end [within] its time is killed. Nothing is read, and no timer runs,
  /// once this returned or the run is disposed of.
  Future<int?> _read(
    Process process, {
    required void Function(String line) onLine,
    required void Function(String words) onError,
    String? input,
    Duration? within,
  }) async {
    if (_disposed) {
      process.kill();
      return null;
    }
    final over = Completer<int?>();
    final heard = <StreamSubscription<String>>[];
    Timer? timer;
    int? exit;
    var open = 2;
    void finish(int? code) {
      if (over.isCompleted) return;
      timer?.cancel();
      for (final each in heard) {
        unawaited(each.cancel());
      }
      over.complete(code);
    }

    void closed() {
      open -= 1;
      if (open == 0 && exit != null) finish(exit);
    }

    _process = process;
    _leave = () => finish(null);
    // A byte that is no UTF-8 reads as a replacement character, never as an end of the run's lines.
    const decoder = Utf8Decoder(allowMalformed: true);
    heard
      ..add(
        process.stdout
            .transform(decoder)
            .transform(const LineSplitter())
            .listen(onLine, onError: (Object _) {}, onDone: closed),
      )
      ..add(process.stderr.transform(decoder).listen(onError, onError: (Object _) {}, onDone: closed));
    if (within != null) {
      timer = Timer(within, () {
        process.kill(ProcessSignal.sigkill);
        onError('It gave no answer in time.');
        finish(-1);
      });
    }
    unawaited(
      process.exitCode.then((code) {
        if (over.isCompleted) return;
        exit = code;
        timer?.cancel();
        if (open == 0) return finish(code);
        timer = Timer(const Duration(seconds: 2), () => finish(code));
      }),
    );
    // A program that ended before reading its input says why through its exit and standard error.
    if (input != null) process.stdin.write(input);
    unawaited(process.stdin.close().then((_) {}, onError: (Object _) {}));
    try {
      return await over.future;
    } finally {
      _process = null;
      _leave = null;
    }
  }

  static String _lastLines(String said) {
    final lines = const LineSplitter().convert(said);
    return lines.skip(lines.length > 4 ? lines.length - 4 : 0).join('\n');
  }

  void _reset(InstallationAction asked) {
    action = asked;
    planned = const [];
    unneeded = null;
    run = null;
    steps = const [];
    _called = null;
    _ahead = null;
    held.clear();
    notes.clear();
    _refusal = null;
    problem = null;
  }

  /// Says why the run cannot go on, before anything of it ran.
  void cannot(String why) => _broken(why);

  void _broken(String why) {
    problem = why;
    _set(InstallationRunPhase.broken);
  }

  void _plannedAs(List<PlannedStep> plan) {
    planned = plan;
    steps = [for (final step in plan) RunStep._(step)];
  }

  /// Takes a task's line: it starts a step of the plan, belongs to the step that runs, or is the entry's own.
  void _take(StepLine line) {
    final named = steps.where((step) => step.planned.task == line.task).firstOrNull;
    if (line.state == 'started' && named?.state == RunStepState.toCome) {
      named!
        ..state = RunStepState.running
        ..startedAt = line.at;
      return;
    }
    final current = runningStep;
    if (current != null) return current._take(line);
    if (line.state == 'failed') _refusal = line.msg;
  }

  void _set(InstallationRunPhase to) {
    phase = to;
    if (to != InstallationRunPhase.running) {
      for (final step in steps) {
        if (step.state == RunStepState.running) step._end(RunStepState.unfinished, null);
      }
    }
    if (!_disposed) notifyListeners();
  }

  /// Stops reading; a run started as root goes on on its machine, and is followed again when the page comes back.
  @override
  void dispose() {
    _disposed = true;
    _process?.kill();
    _leave?.call();
    super.dispose();
  }
}
