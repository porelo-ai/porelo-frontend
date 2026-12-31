import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_frontend/client.dart';

import 'fleet_model.dart';
import 'machines.dart';
import 'shown_address.dart';
import 'shown_text.dart';
import 'start_refusals.dart';

/// Where a start listed among the tasks stands.
enum StartPhase {
  /// Its machine brings it up.
  starting('Starting'),

  /// It has not begun, and waits for something that comes by itself.
  waiting('Waiting'),

  /// It failed or was refused.
  needsYou('Needs you');

  const StartPhase(this.words);

  /// What its chip says.
  final String words;
}

/// What puts a refused start right, with a button that exists for it.
enum StartRepair {
  /// Its agent is signed in.
  signIn('Sign in'),

  /// The machine's vault is unlocked.
  unlock('Unlock the vault');

  const StartRepair(this.words);

  /// What its button says.
  final String words;
}

/// A start as the page of tasks shows it, whoever began it: one its machine lists, or one a building block holds back.
class StartRow {
  /// Constructor taking what the row says and what can be done.
  const StartRow({
    required this.machine,
    required this.fleet,
    required this.id,
    required this.phase,
    required this.title,
    required this.project,
    required this.agent,
    required this.words,
    this.agentName = '',
    this.start,
    this.repair,
  });

  /// The machine it runs on, and no other.
  final Machine machine;

  /// That machine's model, kept with the row: a stop reaches the machine it was pressed for.
  final FleetModel fleet;

  /// Tells its row from every other one of its machine.
  final String id;

  /// Where it stands.
  final StartPhase phase;

  /// What the work is called.
  final String title;

  /// Its project as a person calls it.
  final String project;

  /// What to call its agent; empty where none is settled.
  final String agent;

  /// What it does, waits for, or failed for.
  final String words;

  /// The agent by the name a sign-in names it.
  final String agentName;

  /// The start its machine lists; null for one held back, which has no progress and cannot be stopped.
  final RunningStart? start;

  /// What puts it right; null where there is no button for it.
  final StartRepair? repair;
}

/// [start] as a building block is told of it, the machine's texts made safe to show.
BlockStart blockStartOf(RunningStart start) => BlockStart(
  id: start.id,
  project: start.project,
  task: start.task,
  display: start.shown,
  agent: start.agent,
  callerKey: start.callerKey,
  container: start.container,
  startedAt: DateTime.tryParse(start.startedAt),
  failed: start.failed,
  step: switch (start.step) {
    final step? => BlockStartStep(
      step.step,
      text: saidShown(step.text),
      waitingOn: saidShown(step.waitingOn),
      cause: saidShown(step.cause),
    ),
    null => null,
  },
  done: start.done,
  of: start.of,
  progress: start.progress,
  secondsLeft: start.secondsLeft,
  reason: start.reason,
  detail: _detail(start),
  refusal: start.refusal,
  parameters: start.parameters,
);

String _detail(RunningStart start) =>
    start.detail.map(saidShown).where((line) => line.trim().isNotEmpty).join(' ').trim();

/// What [start] does now and about how long it still takes, as the row says it after the agent; without the time where
/// its machine does not answer, since nothing is known of it then.
String startProgressWords(RunningStart start, {required bool answers}) {
  final told = blockStartOf(start);
  final step = startStepWords(told);
  // The window's own words begin a sentence elsewhere; the machine's keep their case.
  final own = start.step == null || step != told.step!.text.trim();
  return [
    own ? '${step[0].toLowerCase()}${step.substring(1)}' : step,
    if (start.done case final done?)
      if (start.of case final of?) '$done of $of',
  ].join(', ').followedBy(answers ? startTimeLeftWords(told) : 'its machine does not answer');
}

extension on String {
  String followedBy(String? more) => more == null ? this : '$this · $more';
}

/// Why [start] failed on [machine], in words, the agent and the tasks it names called as [fleet], the machine's, does.
String failedStartWords(RunningStart start, {required String machine, required FleetModel fleet}) {
  if (start.refusal case final name?) {
    if (name == 'SignInNeeded') {
      return _notSignedIn(_agentCalled(_agentOf(start.parameters, start.agent), fleet), machine);
    }
    final said = _detail(start);
    final parameters = said.isEmpty ? start.parameters : {'detail': said, ...start.parameters};
    final words = refusalShown(
      startRefusalWords(
        DaemonRefusal(name, parameters),
        machine: machine,
        called: fleet.calledIn(start.project),
        agentCalled: fleet.agentShown,
      ),
    );
    // A refusal without words of its own is said as one a block hands over.
    return words.startsWith('$machine refused (')
        ? namedStartRefusalWords(name, machine: machine)
        : _withTheNextStep(words, machine);
  }
  final said = [_detail(start), saidShown(start.step?.cause ?? '').trim()].where((each) => each.isNotEmpty).firstOrNull;
  if (said == null) {
    return 'Its start failed, and $machine gave no reason in words. Start it again; if it fails again, the log of '
        '$machine says more.';
  }
  final sentence = '.!?'.contains(said[said.length - 1]) ? said : '$said.';
  return 'Its start failed: $sentence ${_nextStep(said)}';
}

/// A reason in the machine's own words says what is wrong, not what to do about it.
String _nextStep(String said) =>
    _diskFull.hasMatch(said) ? 'Free some space, then start it again.' : 'Put that right, then start it again.';

final _diskFull = RegExp(r'\bdisk\b.*\bfull\b|no space left', caseSensitive: false);

/// [words] of a refusal, with the next step where they are only the machine's own reason.
String _withTheNextStep(String words, String machine) =>
    words.startsWith('$machine refused: ') ? '$words ${_nextStep(words)}' : words;

String _agentCalled(String agent, FleetModel fleet) => agent.isEmpty ? '' : fleet.agentShown(agent);

String _notSignedIn(String agent, String machine) =>
    '${agent.isEmpty ? 'The agent' : agent} is not signed in on $machine';

/// What puts the failed [start] right, with the agent a sign-in names; null where there is no button for it.
(StartRepair, String agent)? failedStartRepair(RunningStart start) {
  final agent = _agentOf(start.parameters, start.agent);
  return switch (_repairOf(start.refusal, agent)) {
    final repair? => (repair, agent),
    null => null,
  };
}

StartRepair? _repairOf(String? refusal, String agent) => switch (refusal) {
  'SignInNeeded' when agent.isNotEmpty => StartRepair.signIn,
  'VaultLocked' => StartRepair.unlock,
  _ => null,
};

/// The agent a start is refused for, where the refusal names one, else the start's own.
String _agentOf(Map<String, Object?> parameters, String agent) => switch (parameters['agent']) {
  final String named when named.isNotEmpty => named,
  _ => agent,
};

/// The starts of [machine] that have a row of their own: those under way, those that failed and left no task, and those
/// of [held] its machine knows nothing of yet.
List<StartRow> startRowsOn(Machine machine, FleetModel fleet, {List<BlockHeldStart> held = const []}) {
  String called(String agent) => _agentCalled(agent, fleet);
  String project(String name) => name.isEmpty || name == defaultProject ? 'Default' : name;
  final answers = fleet.reachability == Reachability.connected;
  final starts = fleet.starts ?? const <RunningStart>[];
  // Two blocks may hold back a start of one key, and each has its row.
  final keys = <String>{};
  final known = {for (final each in starts) each.callerKey, for (final each in fleet.tasks) each.callerKey}..remove('');
  return [
    for (final each in starts)
      if (!each.failed || !fleet.tasks.any((task) => fleet.failedStartOf(task)?.id == each.id))
        StartRow(
          machine: machine,
          fleet: fleet,
          id: 'start ${each.id}',
          phase: each.failed ? StartPhase.needsYou : StartPhase.starting,
          title: each.shown,
          project: project(each.project),
          agent: called(each.agent),
          words: each.failed
              ? failedStartWords(each, machine: machine.name, fleet: fleet)
              : startProgressWords(each, answers: answers),
          agentName: _agentOf(each.parameters, each.agent),
          start: each,
          repair: each.failed ? _repairOf(each.refusal, _agentOf(each.parameters, each.agent)) : null,
        ),
    for (final (place, each) in held.indexed)
      if (!known.contains(each.callerKey))
        StartRow(
          machine: machine,
          fleet: fleet,
          id: 'held ${each.callerKey.isNotEmpty && keys.add(each.callerKey) ? each.callerKey : '$place ${each.project} ${each.title}'}',
          phase: each.refusal == null && !each.signInNeeded ? StartPhase.waiting : StartPhase.needsYou,
          title: taskNameShown([each.title]),
          project: project(each.project),
          agent: each.agentLabel == null ? called(each.agent) : lineShownWithin(each.agentLabel!, 80),
          words: switch (each.signInNeeded ? 'SignInNeeded' : each.refusal) {
            null => switch (saidShown(each.waitsFor ?? '').trim()) {
              '' => 'waits',
              final what => what,
            },
            'SignInNeeded' => _notSignedIn(
              each.agentLabel == null
                  ? called(_agentOf(each.parameters, each.agent))
                  : lineShownWithin(each.agentLabel!, 80),
              machine.name,
            ),
            final refusal => _withTheNextStep(
              namedStartRefusalWords(
                refusal,
                machine: machine.name,
                parameters: each.parameters,
                detail: each.detail,
                agentLabel: each.agentLabel,
                called: fleet.calledIn(each.project),
              ),
              machine.name,
            ),
          },
          agentName: _agentOf(each.parameters, each.agent),
          repair: _repairOf(each.signInNeeded ? 'SignInNeeded' : each.refusal, _agentOf(each.parameters, each.agent)),
        ),
  ];
}
