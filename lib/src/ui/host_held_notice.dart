import 'dart:async';

import 'package:flutter/material.dart';
import 'package:porelo_frontend/client.dart';

import '../app/fleet_model.dart';
import '../app/host_hold_words.dart';
import 'dialog_scroll.dart';
import 'tokens.dart';

/// What a host says of the work it holds back after a restart, with the person's Go on: one message for the host's page
/// and for *Needs you*, drawn from the same model so both say the same and lose it together.
///
/// Draws nothing for a host that says no hold, or none; for one that does not answer it says, where [saysNotKnown], that
/// it is not known, and offers no Go on.
class HostHeldNotice extends StatelessWidget {
  /// Constructor taking the host's model and the name the window shows it by.
  const HostHeldNotice({required this.fleet, required this.host, this.saysNotKnown = false, super.key});

  /// The host's model.
  final FleetModel fleet;

  /// The host's name as the window shows it.
  final String host;

  /// Whether a host that does not answer is told as not known; its page does, *Needs you* has its own row for it.
  final bool saysNotKnown;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: fleet,
    builder: (context, _) {
      if (fleet.holdsNotKnown) {
        return saysNotKnown
            ? Text(restartNotKnownWords(host), key: const Key('host-restart-not-known'))
            : const SizedBox.shrink();
      }
      final standing = fleet.startsHeld ?? const <StartsHold>[];
      if (standing.isEmpty) return const SizedBox.shrink();
      // A stop's and the host's hold stand above the restart's message, each on its own: neither ends the other.
      int rank(StartsHold hold) => hold.isEmergency
          ? 0
          : hold.isHost
          ? 1
          : hold.isRestart
          ? 2
          : 3;
      final holds = [...standing]..sort((a, b) => rank(a).compareTo(rank(b)));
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
        key: Key(hold.isEmergency ? 'host-emergency-hold' : 'host-set-hold'),
        width: double.infinity,
        margin: const EdgeInsets.symmetric(vertical: Space.small),
        padding: const EdgeInsets.all(Space.normal),
        decoration: BoxDecoration(color: scheme.errorContainer, borderRadius: BorderRadius.circular(Radii.small)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              hold.isEmergency ? emergencyHeldWords(host, hold) : hostSetHoldWords(host, hold),
              key: Key(hold.isEmergency ? 'host-emergency-says' : 'host-set-hold-says'),
            ),
            if (hold.isEmergency) ...[
              const Text(emergencyStillWorks),
              const SizedBox(height: Space.small),
              FilledButton(key: const Key('host-let-run-on'), onPressed: confirm, child: const Text('Let it run on')),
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
          Text(
            hold.isRestart ? restartedWords(host, restartedAt ?? hold.sinceTime) : otherHoldWords(host, hold),
            key: Key(hold.isRestart ? 'host-restarted-says' : 'host-hold-says'),
          ),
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
    title: Text(widget.hold.isEmergency ? letRunOnQuestion(widget.host) : goOnQuestion(widget.host)),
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
            Text(widget.hold.isEmergency ? letRunOnReleases(widget.host) : goOnReleases),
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
        child: Text(widget.hold.isEmergency ? 'Let it run on' : 'Go on'),
      ),
    ],
  );
}
