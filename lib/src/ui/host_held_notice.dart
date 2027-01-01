import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../app/fleet_model.dart';
import '../app/host_hold_words.dart';
import '../app/machine_page.dart' show countInWords, sentence;
import '../app/protections.dart';
import 'dialog_scroll.dart';
import 'protection_mark.dart';
import 'tokens.dart';

/// The holds that stand on [fleet]'s host, in the order a person needs them.
///
/// A stop's and the host's hold stand above the restart's message, each on its own: neither ends the other.
List<StartsHold> _standing(FleetModel fleet) {
  int rank(StartsHold hold) => hold.isEmergency
      ? 0
      : hold.isHost
      ? 1
      : hold.isRestart
      ? 2
      : 3;
  return [...?fleet.startsHeld]..sort((a, b) => rank(a).compareTo(rank(b)));
}

/// What [hold] on [host] is, in one sentence.
String _holdWords(String host, StartsHold hold, DateTime? restartedAt) => hold.isEmergency
    ? emergencyHeldWords(host, hold)
    : hold.isHost
    ? hostSetHoldWords(host, hold)
    : hold.isRestart
    ? restartedWords(host, restartedAt ?? hold.sinceTime)
    : otherHoldWords(host, hold);

Key _holdKey(StartsHold hold) => hold.isEmergency
    ? const Key('host-emergency-says')
    : hold.isHost
    ? const Key('host-set-hold-says')
    : hold.isRestart
    ? const Key('host-restarted-says')
    : const Key('host-hold-says');

/// The cards a machine's page draws for what [fleet]'s [host] holds back, in the words *Needs you* uses; the restart's
/// names the [tasks] it stopped, which [onOpen] opens. None for a host that says no hold.
List<Widget> heldCards(
  BuildContext context, {
  required FleetModel fleet,
  required String host,
  required List<Task> tasks,
  required void Function(Task task)? onOpen,
}) => [
  for (final hold in _standing(fleet))
    _HeldCard(fleet: fleet, host: host, hold: hold, tasks: hold.isRestart ? tasks : const [], onOpen: onOpen),
];

class _HeldCard extends StatelessWidget {
  const _HeldCard({
    required this.fleet,
    required this.host,
    required this.hold,
    required this.tasks,
    required this.onOpen,
  });

  final FleetModel fleet;
  final String host;
  final StartsHold hold;
  final List<Task> tasks;
  final void Function(Task task)? onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant);
    final title = theme.textTheme.titleMedium?.copyWith(fontSize: theme.textTheme.titleLarge?.fontSize);
    final stopped = tasks.length;
    final under = hold.isEmergency
        ? emergencyHoldsBack
        : hold.isRestart
        ? (stopped == 0
              ? heldWorkWords
              : stopped == 1
              ? 'It goes on from where it was once you say so.'
              : 'They go on from where they were once you say so.')
        : null;
    final button = FilledButton(
      key: hold.isEmergency ? const Key('host-let-run-on') : const Key('host-go-on'),
      onPressed: () => unawaited(confirmLift(context, fleet: fleet, host: host, hold: hold)),
      child: Text(hold.isEmergency ? 'Lift the stop' : 'Go on'),
    );
    return Container(
      key: hold.isEmergency
          ? const Key('host-emergency-hold')
          : hold.isHost
          ? const Key('host-set-hold')
          : const Key('host-restarted'),
      padding: const EdgeInsets.all(Space.card),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        border: Border.all(color: scheme.primary, width: Sizes.waitingBorder),
        borderRadius: BorderRadius.circular(Radii.medium),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: Space.tight,
            children: [
              Text(_holdWords(host, hold, fleet.holds?.restartedAt), key: _holdKey(hold), style: title),
              if (stopped > 0)
                Text('${sentence(countInWords(stopped))} ${stopped == 1 ? 'task' : 'tasks'} stopped.', style: title),
            ],
          ),
          if (under != null) ...[const SizedBox(height: Space.tight), Text(under, style: muted)],
          if (stopped > 0) const SizedBox(height: Space.normal),
          for (final task in tasks) ...[
            const Divider(height: Sizes.divider),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: TextButton(
                          key: ValueKey('machine-held ${task.name}'),
                          style: TextButton.styleFrom(padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
                          onPressed: onOpen == null ? null : () => onOpen!(task),
                          child: Text(task.shown),
                        ),
                      ),
                      // The page this card stands on lists the missing protections in words.
                      ProtectionMark.sign(fleet: fleet, machine: host, own: OwnProtection.of(task)),
                    ],
                  ),
                ),
                const SizedBox(width: Space.normal),
                Flexible(child: Text('project ${task.project}', style: muted)),
              ],
            ),
          ],
          // Only the host lifts its own hold, so nothing here offers to.
          if (!hold.isHost) ...[
            const SizedBox(height: Space.normal),
            Wrap(
              spacing: Space.normal,
              runSpacing: Space.small,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                button,
                if (hold.isRestart)
                  Text(
                    'This also lets work start by itself again, for all your projects on $host.',
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// What a host says of the work it holds back, with the person's Go on, as a row of *Needs you* draws it; the host's
/// page draws [heldCards] from the same model, so both say the same and lose it together.
///
/// Draws nothing for a host that says no hold, or none, nor for one that does not answer.
class HostHeldNotice extends StatelessWidget {
  /// Constructor taking the host's model and the name the window shows it by.
  const HostHeldNotice({required this.fleet, required this.host, super.key});

  /// The host's model.
  final FleetModel fleet;

  /// The host's name as the window shows it.
  final String host;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: fleet,
    builder: (context, _) {
      final holds = _standing(fleet);
      if (fleet.holdsNotKnown || holds.isEmpty) return const SizedBox.shrink();
      final restartedAt = fleet.holds?.restartedAt;
      return Column(
        key: const Key('host-restarted'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [for (final hold in holds) _hold(context, hold, restartedAt)],
      );
    },
  );

  Widget _hold(BuildContext context, StartsHold hold, DateTime? restartedAt) {
    void confirm() => unawaited(confirmLift(context, fleet: fleet, host: host, hold: hold));
    final scheme = Theme.of(context).colorScheme;
    if (hold.isEmergency || hold.isHost) {
      return Container(
        key: hold.isEmergency ? const Key('host-emergency-hold') : const Key('host-set-hold'),
        width: double.infinity,
        margin: const EdgeInsets.symmetric(vertical: Space.small),
        padding: const EdgeInsets.all(Space.normal),
        decoration: BoxDecoration(color: scheme.errorContainer, borderRadius: BorderRadius.circular(Radii.small)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_holdWords(host, hold, restartedAt), key: _holdKey(hold)),
            if (hold.isEmergency) ...[
              const Text(emergencyHoldsBack),
              const SizedBox(height: Space.small),
              FilledButton(key: const Key('host-let-run-on'), onPressed: confirm, child: const Text('Lift the stop')),
            ],
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.small),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_holdWords(host, hold, restartedAt), key: _holdKey(hold)),
          if (hold.isRestart) const Text(heldWorkWords),
          const SizedBox(height: Space.small),
          FilledButton(key: const Key('host-go-on'), onPressed: confirm, child: const Text('Go on')),
        ],
      ),
    );
  }
}

/// Asks once whether [hold] on [host] is to be lifted, and lifts it, the one hold the person saw, on that host alone.
Future<void> confirmLift(
  BuildContext context, {
  required FleetModel fleet,
  required String host,
  required StartsHold hold,
}) => showDialog<void>(
  context: context,
  builder: (context) => _GoOnDialog(fleet: fleet, host: host, hold: hold),
);

class _GoOnDialog extends StatefulWidget {
  const _GoOnDialog({required this.fleet, required this.host, required this.hold});

  final FleetModel fleet;
  final String host;
  final StartsHold hold;

  @override
  State<_GoOnDialog> createState() => _GoOnDialogState();
}

class _GoOnDialogState extends State<_GoOnDialog> {
  bool _asking = false;
  String? _refused;

  Future<void> _goOn() async {
    setState(() {
      _asking = true;
      _refused = null;
    });
    final result = await widget.fleet.goOn(widget.hold);
    if (!mounted) return;
    if (result.outcome == GoOn.refused) {
      setState(() {
        _asking = false;
        _refused = result.words;
      });
      return;
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.hold.isEmergency ? liftStopQuestion(widget.host) : goOnQuestion(widget.host)),
    content: SizedBox(
      width: Sizes.dialogMedium,
      child: DialogScroll(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.hold.isRestart)
              Text(restartedWords(widget.host, widget.fleet.holds?.restartedAt ?? widget.hold.sinceTime))
            else if (widget.hold.isEmergency)
              Text(emergencyHeldWords(widget.host, widget.hold))
            else
              Text(otherHoldWords(widget.host, widget.hold)),
            const SizedBox(height: Space.small),
            Text(widget.hold.isEmergency ? liftStopReleases(widget.host) : goOnReleases),
            const SizedBox(height: Space.small),
            const Text(goOnTouchesNoOther),
            if (othersStayWords(widget.host, widget.hold, widget.fleet.startsHeld ?? const []) case final stays?) ...[
              const SizedBox(height: Space.small),
              Text(stays, key: const Key('host-go-on-others')),
            ],
            if (_refused case final words?) ...[
              const SizedBox(height: Space.small),
              Text(words, key: const Key('host-go-on-refused')),
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(onPressed: _asking ? null : () => Navigator.pop(context), child: const Text('Not yet')),
      FilledButton(
        key: const Key('host-go-on-confirm'),
        onPressed: _asking ? null : _goOn,
        child: Text(widget.hold.isEmergency ? 'Lift the stop' : 'Go on'),
      ),
    ],
  );
}
