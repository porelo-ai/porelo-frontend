import 'dart:io' show File;

import 'package:porelo_host/porelo_host.dart'
    show
        Exit,
        GivenServer,
        HostPlan,
        HostPreparationSettings,
        HostRun,
        LocalPerson,
        PlannedStep,
        Remote,
        RemoteResult,
        Step,
        StepState,
        quoteForAShell;

import 'installation_commands.dart' show installationEntry;
import 'installation_run.dart';
import 'machine_setup.dart' show MachineSetupFailed;
import 'root_there.dart';
import 'wanted_parts.dart';

/// The name porelo-host gives [part], or null for one the setup script installs.
String? featureOf(WantedPart part) => switch (part) {
  WantedPart.chat => 'matrix',
  WantedPart.forge => 'forge',
  WantedPart.vms => 'vm-pool',
  WantedPart.filter || WantedPart.gvisor => null,
};

/// [features] with what the VM pool needs beside it, once each.
Set<String> featuresWith(Iterable<String> features) => {
  ...features,
  if (features.contains('vm-pool')) ...const ['forge', 'kvm'],
};

/// Hears how far the parts of a machine are: what happens `now` in words, and each line for the output.
typedef PartsSay = void Function({String? now, String? line});

/// Says each step of a run to [_say] as it starts. The output names a step only once the machine did not skip it: the
/// machine says so right after the start, and a name left there reads as something that was installed.
class SetupSteps {
  /// Constructor taking who hears it.
  SetupSteps(this._say);

  final PartsSay _say;
  final _titles = <String, String>{};
  String? _now;
  ({String task, String words})? _begun;

  /// Why the machine stopped, or null while it did not.
  String? why;

  /// Takes the steps ahead, whose words a start may leave out.
  void plan(Iterable<PlannedStep> steps) {
    for (final each in steps) {
      _titles[each.task] = each.text;
    }
  }

  /// [task] starts, in its own words [text] or those of the plan.
  void started(String task, [String? text]) {
    goesOn();
    final words = text ?? _titles[task];
    if (words == null) return;
    _begun = (task: task, words: words);
    _say(now: words);
  }

  /// The machine left [task] out.
  void skipped(String task) {
    if (_begun?.task != task) return goesOn();
    _begun = null;
    if (_now case final before?) _say(now: before);
  }

  /// The step that began runs, or did: its name goes into the output, ahead of what follows.
  void goesOn() {
    if (_begun?.words case final words?) {
      _begun = null;
      _now = words;
      _say(line: words);
    }
  }

  /// One more line of the output.
  void line(String text) {
    goesOn();
    _say(line: text);
  }

  /// Takes a step of `porelo-host`.
  void take(Step step) {
    switch (step.state) {
      case StepState.plan:
        plan(step.steps);
      case StepState.started:
        started(step.step, step.text);
      case StepState.done when step.skipped:
        skipped(step.step);
      case StepState.refused:
        // A failed task's words are its fix as well.
        why = {step.words, step.fix}.nonNulls.where((each) => each.trim().isNotEmpty).join('\n');
        line(why!);
      case StepState.note when step.words != null:
        line(step.words!);
      default:
        goesOn();
    }
  }
}

/// Installs what a machine gets besides Porelo and its agents, once Porelo is there; null where nothing is wanted.
typedef PartsInstall = Future<void> Function(PartsSay say);

/// Installs [features] through the machine's own installation entry, for [person]. The entry runs in the background
/// there and is followed as the login, so a lost connection breaks nothing off.
///
/// The run it named is followed again until the machine said how it ended, and only then another one is started. [run]
/// is one that was left, and [remember] keeps the name of each once it is known, and null once it ended.
PartsInstall partsByTheEntry(
  RootThere there,
  List<String> features, {
  required String person,
  String? run,
  Future<void> Function(String? run)? remember,
}) => (say) async {
  if (run == null) {
    final call = [installationEntry, '--detach', 'install', ...features, '--person', person];
    final started = await there.asRoot(call.map(quoteForAShell).join(' '));
    final lines = '${started.stdout}'.split('\n').map(EntryLine.read).nonNulls;
    run = lines.whereType<RunLine>().firstOrNull?.run;
    if (run == null) {
      final refused = lines.whereType<RefusedLine>().firstOrNull?.msg ?? '${started.stderr}'.trim().split('\n').last;
      throw MachineSetupFailed(
        'The parts could not be installed (exit ${started.exitCode})${refused.isEmpty ? '.' : ': $refused'}',
      );
    }
    await remember?.call(run);
  }
  final steps = SetupSteps(say);
  int? exit;
  String? why;
  // Whether the machine said that the run is over, or that it has none of that name.
  var over = false;
  await there.asTheLogin(
    '$installationEntry follow ${quoteForAShell(run!)}',
    onLine: (line) {
      switch (EntryLine.read(line)) {
        case PlanLine(steps: final ahead):
          steps.plan(ahead);
        case StepLine(:final task, state: 'started'):
          steps.started(task);
        case StepLine(:final task, state: 'skipped'):
          steps.skipped(task);
        case StepLine(state: 'failed', :final msg):
          why = msg;
          over = over || msg == 'No run named $run';
          steps.line(msg);
        case StepLine():
          steps.goesOn();
        case OutputLine(:final text):
          steps.line(text);
        case NoteLine(:final msg):
          steps.line(msg);
        case RefusedLine(:final msg):
          why = msg;
        case EndLine(exit: final code):
          steps.goesOn();
          exit = code;
          over = true;
        case LostLine():
          why = 'The machine started again meanwhile.';
          over = true;
        default:
      }
    },
  );
  if (exit == 0) return;
  if (over) {
    run = null;
    await remember?.call(null);
  }
  throw MachineSetupFailed(
    exit == null && why == null
        ? 'The connection to the machine was lost while its parts were installed. They go on there; try again to see '
              'how they ended.'
        : 'The parts could not be installed: ${why ?? 'exit $exit'}',
  );
};

/// Sets a server without an organization up by the collection this window carries: [features], and its memory shared
/// evenly among [people]. [person] is its first person, whose number there [uid] answers. [porelo] is the `porelo-host`
/// beside which the collection lies.
PartsInstall partsOfAnOwnServer(
  RootThere there, {
  required String address,
  required String person,
  required Future<int> Function() uid,
  required int people,
  required List<String> features,
  required bool snapshots,
  required String porelo,
}) => (say) async {
  final steps = SetupSteps(say);
  final run = HostRun(
    // Every connection that `there` opens checks the machine's key itself, so none is given.
    server: GivenServer(address: address, hostKey: ''),
    remote: _ByRoot(there),
    resolvedExecutable: porelo,
    emit: steps.take,
  );
  final code = await run.up(
    HostPlan(
      hostName: _lockName(address),
      publicKey: '',
      distribution: snapshots ? 'snapshots' : 'releases',
      person: LocalPerson(login: person, uid: await uid()),
      preparationSettings: HostPreparationSettings(people: people).withFeatures(featuresWith(features)),
    ),
  );
  if (code == Exit.done) return;
  final why = steps.why;
  throw MachineSetupFailed(
    'The server could not be set up for its people (exit $code)${why == null ? '.' : ': ${why.split('\n').last}'}',
  );
};

/// The name this computer locks the setup of [address] by.
String _lockName(String address) {
  final label = address.toLowerCase().replaceAll(RegExp('[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  return label.length > 63 ? label.substring(0, 63).replaceAll(RegExp(r'-+$'), '') : label;
}

/// The way `up` reaches a machine whose login is not root: every command as root the way the setup script went.
class _ByRoot implements Remote {
  const _ByRoot(this._there);

  final RootThere _there;

  @override
  Future<RemoteResult> run(
    String host,
    String user,
    String command, {
    String? input,
    void Function(String line)? onLine,
  }) async {
    final ran = await _there.asRoot(command, input: input, onLine: onLine);
    return RemoteResult(ran.exitCode, '${ran.stderr}');
  }

  @override
  Future<RemoteResult> copy(String host, String user, String from, String to) async {
    final ran = await _there.asRoot('umask 077; cat > ${quoteForAShell(to)}', bytes: await File(from).readAsBytes());
    return RemoteResult(ran.exitCode, '${ran.stderr}');
  }
}
