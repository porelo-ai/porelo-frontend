import 'package:flutter/material.dart';

import '../../app/loopback_carrier.dart' show CarrierBudget;
import '../../app/settings.dart';
import '../tokens.dart';

/// Asks how many connections wait ready for each service, starting from what [settings] keeps now. Answers the number,
/// or null where the person cancelled.
Future<int?> askReadyRelays(BuildContext context, Settings settings) {
  int? value = settings.readyRelays;
  return showDialog<int>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) {
        final count = value;
        final valid = count != null && count >= 0 && count <= CarrierBudget.mostReady;
        return AlertDialog(
          title: const Text('Connections held ready'),
          content: SizedBox(
            width: Sizes.dialogNarrow,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'A press is answered sooner when a connection waits for it. Each one takes about '
                  '${CarrierBudget.megabytesEach} MB on the machine for each service while a page of it is open.',
                ),
                const SizedBox(height: Space.normal),
                TextFormField(
                  initialValue: '${settings.readyRelays}',
                  keyboardType: TextInputType.number,
                  onChanged: (text) => update(() => value = int.tryParse(text)),
                  decoration: InputDecoration(
                    labelText: 'For each service, 0 to ${CarrierBudget.mostReady}',
                    helperText: '0 holds none: each request starts its own.',
                    errorText: valid ? null : 'Enter a whole number from 0 to ${CarrierBudget.mostReady}.',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            FilledButton(onPressed: valid ? () => Navigator.pop(context, count) : null, child: const Text('Keep')),
          ],
        );
      },
    ),
  );
}
