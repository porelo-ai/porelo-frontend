import 'package:material_ui/material_ui.dart';

import '../app/fleet_model.dart';
import 'how_long.dart';

/// What a page of a machine says while the machine does not answer: that, why, how old its rows are, and the way to
/// ask again.
class MachineNotAnswering extends StatelessWidget {
  /// The words about [machine], watched by [fleet], whose rows were read at [readAt], null where that is not known.
  const MachineNotAnswering({
    required this.machine,
    required this.fleet,
    required this.readAt,
    required this.onTryAgain,
    super.key,
  });

  /// The machine's name.
  final String machine;

  /// What watches the machine.
  final FleetModel fleet;

  /// When the page's rows were read last.
  final DateTime? readAt;

  /// Asks the machine again.
  final VoidCallback onTryAgain;

  @override
  Widget build(BuildContext context) {
    final readAgo = howLongSince(readAt);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          fleet.notNow?.stopped ?? false ? 'Stopped' : '$machine does not answer.',
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
        if (fleet.notNow case final notNow?) Text(notNow.message),
        Text(readAgo == null ? 'The read time of these rows is not known.' : 'Read $readAgo ago; last known rows.'),
        TextButton(key: const Key('machine-section-retry'), onPressed: onTryAgain, child: const Text('Try again')),
      ],
    );
  }
}
