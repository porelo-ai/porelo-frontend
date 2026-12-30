import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../app/fleet_model.dart';
import '../app/host_hold_words.dart';
import '../app/machine_page.dart' show sentence;
import '../app/machines.dart';
import 'dialog_scroll.dart';
import 'host_held_notice.dart';
import 'tokens.dart';

/// One hold that keeps unattended work back on a machine: an emergency stop's, or one the host set.
typedef HeldMachine = ({Machine machine, FleetModel fleet, StartsHold hold});

/// What an emergency stop or the host holds on the machines watched, an emergency stop's first; nothing of a machine
/// that does not answer, whose holds are not known.
List<HeldMachine> heldMachines(Machines machines) {
  final held = <HeldMachine>[
    for (final machine in machines.all)
      if (machines.watching(machine) case final fleet? when !fleet.holdsNotKnown)
        for (final hold in fleet.startsHeld ?? const <StartsHold>[])
          if (hold.isEmergency || hold.isHost) (machine: machine, fleet: fleet, hold: hold),
  ];
  return [...held.where((each) => each.hold.isEmergency), ...held.where((each) => !each.hold.isEmergency)];
}

/// *Lift the stop* in the title bar, beside the hand that set it: on every page while an emergency stop holds a
/// machine, and gone once none does. One held machine is lifted by its question; several are listed.
class LiftStopButton extends StatelessWidget {
  /// Constructor taking the machines watched.
  const LiftStopButton({required this.machines, super.key});

  /// The machines watched.
  final Machines machines;

  @override
  Widget build(BuildContext context) => _Holds(
    machines: machines,
    builder: (context, held) {
      if (!held.any((each) => each.hold.isEmergency)) return const SizedBox.shrink();
      final scheme = Theme.of(context).colorScheme;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.tight),
        child: FilledButton(
          key: const Key('lift-stop-bar'),
          style: FilledButton.styleFrom(
            backgroundColor: scheme.error,
            foregroundColor: scheme.onError,
            padding: const EdgeInsets.symmetric(horizontal: Space.normal),
          ),
          onPressed: () => unawaited(_lift(context, held)),
          child: const Text('Lift the stop'),
        ),
      );
    },
  );

  Future<void> _lift(BuildContext context, List<HeldMachine> held) {
    if (held case [final only]) {
      return confirmLift(context, fleet: only.fleet, host: only.machine.name, hold: only.hold);
    }
    return showDialog<void>(
      context: context,
      builder: (context) => _HeldList(machines: machines),
    );
  }
}

/// Builds with what is held now, again at each change on any machine.
class _Holds extends StatelessWidget {
  const _Holds({required this.machines, required this.builder});

  final Machines machines;
  final Widget Function(BuildContext context, List<HeldMachine> held) builder;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: machines,
    builder: (context, _) => ListenableBuilder(
      listenable: Listenable.merge([for (final machine in machines.all) machines.watching(machine)]),
      builder: (context, _) => builder(context, heldMachines(machines)),
    ),
  );
}

/// The machines held, each with who stopped it and when, to lift one or all.
class _HeldList extends StatefulWidget {
  const _HeldList({required this.machines});

  final Machines machines;

  @override
  State<_HeldList> createState() => _HeldListState();
}

class _HeldListState extends State<_HeldList> {
  /// The holds being lifted now, by their ids.
  final Set<String> _lifting = {};

  /// Why a hold was not lifted, by its id.
  final Map<String, String> _refused = {};

  Future<void> _lift(HeldMachine held) async {
    setState(() {
      _lifting.add(held.hold.id);
      _refused.remove(held.hold.id);
    });
    final result = await held.fleet.goOn(held.hold);
    if (!mounted) return;
    setState(() {
      _lifting.remove(held.hold.id);
      if (result.outcome == GoOn.refused) _refused[held.hold.id] = result.words;
    });
  }

  @override
  Widget build(BuildContext context) => _Holds(
    machines: widget.machines,
    builder: (context, held) {
      final mine = held.where((each) => each.hold.isEmergency).toList();
      return AlertDialog(
        title: const Text('Lift the stop'),
        content: SizedBox(
          width: Sizes.dialogMedium,
          child: DialogScroll(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  mine.isEmpty
                      ? 'No emergency stop holds a machine any more.'
                      : 'Work that runs unattended may start again where you lift the stop. Nothing that was stopped '
                            'starts by this: you start it again from its row.',
                ),
                for (final each in held) ...<Widget>[const Divider(height: Space.wide), _row(context, each)],
              ],
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
          if (mine.length > 1)
            FilledButton(
              key: const Key('lift-stop-all'),
              onPressed: _lifting.isNotEmpty ? null : () => mine.forEach(_lift),
              child: const Text('Lift all'),
            ),
        ],
      );
    },
  );

  Widget _row(BuildContext context, HeldMachine held) => Row(
    key: ValueKey<String>('lift-stop-row ${held.machine.name} ${held.hold.id}'),
    children: <Widget>[
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(held.machine.name, style: Theme.of(context).textTheme.titleSmall),
            Text(
              held.hold.isEmergency
                  ? sentence(stoppedWords(held.hold))
                  : hostSetHoldWords(held.machine.name, held.hold),
            ),
            if (_refused[held.hold.id] case final why?)
              Text(why, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        ),
      ),
      if (held.hold.isEmergency) ...<Widget>[
        const SizedBox(width: Space.normal),
        OutlinedButton(
          key: ValueKey<String>('lift-stop ${held.machine.name}'),
          onPressed: _lifting.contains(held.hold.id) ? null : () => unawaited(_lift(held)),
          child: const Text('Lift'),
        ),
      ],
    ],
  );
}
