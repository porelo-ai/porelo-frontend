import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart' show taskNameShown;

import '../app/emergency_stop.dart';
import '../app/fleet_backend.dart';
import '../app/fleet_model.dart';
import '../app/machine_functions.dart';
import '../app/machine_page.dart' show countInWords;
import '../app/protections.dart';
import 'protected_words.dart';
import 'protection_mark.dart';
import 'tokens.dart';
import 'dialog_scroll.dart';

/// Asks before stopping everything, then says what survived.
///
/// Two things it will not do. **It never stops on the first press** — what would be stopped is
/// shown first, and agreeing to it is a second, separate act. And **the stop is never the default
/// choice**: leaving is, so a stray Return or a mis-aimed click carries nothing.
///
/// [machine] is the one it stops on, and [projectOf] says which project a stopped task is of, where that is known;
/// [fleet] is its model, which says what protection the tasks there lack.
Future<void> openEmergencyStop(
  BuildContext context, {
  required EmergencyStop stopping,
  required String machine,
  required String? Function(String task) projectOf,
  required VoidCallback onStopEverything,
  FleetModel? fleet,
}) => showDialog<void>(
  context: context,
  builder: (context) => EmergencyStopDialog(
    stopping: stopping,
    machine: machine,
    projectOf: projectOf,
    onStopEverything: onStopEverything,
    fleet: fleet,
  ),
);

/// The dialog itself, separated so it can be built directly in a test.
class EmergencyStopDialog extends StatelessWidget {
  /// Constructor taking the model, the machine, which project a task is of, and what agreeing does.
  const EmergencyStopDialog({
    required this.stopping,
    required this.machine,
    required this.projectOf,
    required this.onStopEverything,
    this.fleet,
    super.key,
  });

  /// What would be stopped, and what was.
  final EmergencyStop stopping;

  /// The machine everything stops on.
  final String machine;

  /// The project of a task, or null where it is not known.
  final String? Function(String task) projectOf;

  /// Stops everything.
  final VoidCallback onStopEverything;

  String _called(String task) => fleet?.shownOf(task) ?? taskNameShown([task]);

  /// The machine's model; null where it is not watched, and nothing is known of its tasks then.
  final FleetModel? fleet;

  /// The line of the task [name] with the sign of what its machine lacks, whose words stand once under all of them, and
  /// under the line what the task itself lacks: the answer names tasks only, the machine's list says the rest.
  Widget _marked(String name, Text line) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Flexible(child: line),
          ProtectionMark.sign(fleet: fleet, machine: machine),
        ],
      ),
      ProtectionMark(
        fleet: null,
        machine: machine,
        own: _ownOf(fleet, name),
        padding: const EdgeInsets.only(left: Space.normal, top: Space.tight, bottom: Space.tight),
      ),
    ],
  );

  Widget get _markWords => ProtectionMark(
    fleet: fleet,
    machine: machine,
    padding: const EdgeInsets.only(top: Space.normal),
  );

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: stopping,
    builder: (context, _) {
      final scheme = Theme.of(context).colorScheme;
      final done = stopping.done;
      final preview = stopping.preview;

      return AlertDialog(
        title: Text(
          done == null
              ? 'Stop everything on $machine?'
              : stopping.stoppedAll
              ? 'Everything is stopped'
              : done.allSurviving.isNotEmpty
              ? 'Stopped, but some helpers still run'
              // The machine did not say which helpers outlived the stop: neither all stopped nor some left.
              : 'Stopped',
        ),
        content: SizedBox(
          width: Sizes.emergencyStopDialog,
          child: DialogScroll(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (stopping.problem != null)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(Space.normal),
                    decoration: BoxDecoration(
                      color: scheme.errorContainer,
                      borderRadius: BorderRadius.circular(Radii.small),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(stopping.problem!, key: const Key('stop-problem')),
                        // The stop needs no preview: it stops whatever runs there, which nobody could say beforehand.
                        if (stopping.previewFailed) ...<Widget>[
                          const SizedBox(height: Space.small),
                          const Text(
                            'What would stop is not known. Stop everything still stops every piece of work that runs '
                            'there; nothing is removed.',
                            key: Key('stop-unknown'),
                          ),
                        ],
                      ],
                    ),
                  )
                else if (done != null) ...<Widget>[
                  Text(stopping.words, key: const Key('stop-result'), style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: Space.normal),
                  // The sentence that keeps somebody from going looking for work that is
                  // still there. It stops; it does not clear away.
                  const Text(
                    'Every workspace, every log and every commit that never reached the gate '
                    'is exactly where it was.',
                    key: Key('nothing-was-removed'),
                  ),
                  const SizedBox(height: Space.wide),
                  Text('What was stopped', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: Space.tight),
                  // Named as its row is, where it is started again.
                  for (final task in done.tasks)
                    Padding(
                      padding: const EdgeInsets.only(top: Space.tight),
                      child: _marked(
                        task.name,
                        Text(
                          task.helpers == 0
                              ? _called(task.name)
                              : '${_called(task.name)}  ·  ${task.helpers} '
                                    '${task.helpers == 1 ? 'helper' : 'helpers'}',
                          key: const Key('stopped-task'),
                          style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                        ),
                      ),
                    ),
                  if (done.tasks.isNotEmpty) _markWords,
                  if (done.allSurviving.isNotEmpty) ...<Widget>[
                    const SizedBox(height: Space.wide),
                    Text('Still running, and not stopped by this', style: Theme.of(context).textTheme.labelLarge),
                    const SizedBox(height: Space.tight),
                    const Text(
                      'These outlived their stop. Nothing here can end them; they have to be '
                      'killed on the machine by hand.',
                    ),
                    for (final helper in done.allSurviving)
                      Padding(
                        padding: const EdgeInsets.only(left: Space.small, top: Space.tight),
                        child: Text(
                          helper,
                          key: const Key('surviving-helper'),
                          style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                        ),
                      ),
                  ],
                  const SizedBox(height: Space.wide),
                  Text('Getting back to work', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: Space.tight),
                  for (final step in stopping.howToRecover)
                    Padding(
                      padding: const EdgeInsets.only(top: Space.tight),
                      child: Text('· $step', key: const Key('how-to-recover')),
                    ),
                ] else ...<Widget>[
                  if (stopping.busy)
                    const Text('Asking what is running…')
                  else if (preview != null) ...<Widget>[
                    Text(key: const Key('what-would-stop'), switch (preview.stopped) {
                      0 => 'Nothing is running on $machine, so this stops no work.',
                      1 => 'This one task on $machine stops at once:',
                      // "these", never a total: a task already stopped is not in the answer.
                      final many => 'These ${countInWords(many)} tasks on $machine stop at once:',
                    }),
                    const SizedBox(height: Space.small),
                    for (final task in preview.tasks)
                      Padding(
                        padding: const EdgeInsets.only(left: Space.small, top: Space.tight),
                        child: _marked(
                          task.name,
                          Text(switch (projectOf(task.name)) {
                            final project? => '· ${_called(task.name)}, project $project',
                            null => '· ${_called(task.name)}',
                          }, key: ValueKey('would-stop ${task.name}')),
                        ),
                      ),
                    if (preview.tasks.isNotEmpty) _markWords,
                  ],
                  const SizedBox(height: Space.normal),
                  // Said before the button, not after it. Somebody hesitating over this needs
                  // to know it is recoverable more than they need to know what it costs.
                  const Text(
                    'Nothing is removed: workspaces, logs and commits stay. You start each task again from its row. '
                    'Other machines go on.',
                    key: Key('nothing-will-be-removed'),
                  ),
                  if (preview != null) ...<Widget>[
                    const SizedBox(height: Space.normal),
                    // Said with nothing running too: the hold is what a stop changes on such a machine.
                    Text(EmergencyStop.holdWords(preview), key: const Key('what-would-hold')),
                  ],
                ],
              ],
            ),
          ),
        ),
        actions: <Widget>[
          if (done != null || stopping.unsupported)
            FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Right'))
          else ...<Widget>[
            // The default: a stray Return leaves rather than stops a machine.
            FilledButton(
              key: const Key('leave-it-running'),
              autofocus: true,
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Let it run'),
            ),
            FilledButton(
              key: const Key('stop-it-all'),
              onPressed: stopping.canStop ? onStopEverything : null,
              style: FilledButton.styleFrom(backgroundColor: scheme.error, foregroundColor: scheme.onError),
              child: const Text('Stop everything'),
            ),
          ],
        ],
      );
    },
  );
}

/// What the machine of [fleet] recorded of its task [name].
OwnProtection _ownOf(FleetModel? fleet, String name) =>
    OwnProtection.ofListed(fleet?.tasks.where((each) => each.name == name).firstOrNull);

/// Asks before stopping everything on every machine, then says what survived on each.
///
/// The same two refusals as one machine's: nothing stops on the first press, and leaving is the
/// default. Each machine is asked on its own, so one that cannot be reached says so and the others
/// still stop. [fleets] are their models by the same names: a machine that says it does not offer the stop is asked
/// nothing and stands here as not stopped, and one that lacks a protection says so where it names its tasks.
Future<void> openEmergencyStopEverywhere(
  BuildContext context, {
  required Map<String, FleetBackend> machines,
  Map<String, FleetModel> fleets = const {},
}) => showDialog<void>(
  context: context,
  builder: (context) => _Everywhere(machines: machines, fleets: fleets),
);

class _Everywhere extends StatefulWidget {
  const _Everywhere({required this.machines, required this.fleets});

  final Map<String, FleetBackend> machines;
  final Map<String, FleetModel> fleets;

  @override
  State<_Everywhere> createState() => _EverywhereState();
}

class _EverywhereState extends State<_Everywhere> {
  late final Map<String, EmergencyStop> _stops = <String, EmergencyStop>{
    for (final name in widget.machines.keys)
      if (hasPart(widget.fleets[name], MachinePart.stopEverything)) name: EmergencyStop(),
  };
  bool _stopped = false;

  @override
  void initState() {
    super.initState();
    for (final MapEntry(:key, :value) in _stops.entries) {
      value.addListener(_changed);
      value.consider(widget.machines[key]!);
    }
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _stopEverything() async {
    setState(() => _stopped = true);
    await Future.wait(<Future<void>>[
      for (final MapEntry(:key, :value) in _stops.entries) value.stopEverything(widget.machines[key]!),
    ]);
  }

  String _about(EmergencyStop? stop, FleetModel? fleet) {
    if (stop == null) return 'not stopped this way. Its Porelo does not offer stopping everything.';
    if (stop.busy) return 'asking…';
    if (stop.problem != null) return stop.problem!;
    if (stop.done != null) return stop.words;
    final preview = stop.preview;
    if (preview == null) return '';
    final work = preview.tasks.isEmpty
        ? 'nothing is running'
        : 'would stop ${preview.tasks.map((task) => fleet?.shownOf(task.name) ?? taskNameShown([task.name])).join(', ')}';
    return '$work. ${EmergencyStop.holdWords(preview)}';
  }

  @override
  Widget build(BuildContext context) {
    final red = Theme.of(context).colorScheme.error;
    return AlertDialog(
      title: const Text('Stop everything on every machine?'),
      content: SizedBox(
        width: Sizes.emergencyStopDialog,
        child: DialogScroll(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Text(
                'Work is stopped, never removed: every workspace, log and commit stays '
                'where it is, and Start brings each piece of work back.',
              ),
              const SizedBox(height: Space.normal),
              for (final name in widget.machines.keys)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.small),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        key: ValueKey<String>('everywhere $name'),
                        TextSpan(
                          children: <InlineSpan>[
                            TextSpan(
                              text: name,
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            TextSpan(text: ': ${_about(_stops[name], widget.fleets[name])}'),
                          ],
                        ),
                      ),
                      // The tasks of a machine are named in one sentence here, so the weaker ones are named below it.
                      if (_stops[name]?.done?.tasks ?? _stops[name]?.preview?.tasks case final tasks?
                          when tasks.isNotEmpty)
                        WeakerTasks(
                          fleet: widget.fleets[name],
                          machine: name,
                          tasks: [
                            for (final task in tasks)
                              (
                                shown: widget.fleets[name]?.shownOf(task.name) ?? taskNameShown([task.name]),
                                own: _ownOf(widget.fleets[name], task.name),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(),
          child: Text(_stopped ? 'Close' : 'Leave it'),
        ),
        if (!_stopped && _stops.isNotEmpty)
          FilledButton(
            key: const Key('stop-everywhere-now'),
            style: FilledButton.styleFrom(backgroundColor: red),
            onPressed: _stopEverything,
            child: const Text('Stop everything everywhere'),
          ),
      ],
    );
  }

  @override
  void dispose() {
    for (final stop in _stops.values) {
      stop
        ..removeListener(_changed)
        ..dispose();
    }
    super.dispose();
  }
}
