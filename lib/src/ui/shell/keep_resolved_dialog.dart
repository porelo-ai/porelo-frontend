import 'package:material_ui/material_ui.dart';

import '../../app/settings.dart';
import '../tokens.dart';

/// Asks how many minutes rows that were resolved stay listed, starting from what [settings] keeps now. Answers the
/// minutes, or null where the person cancelled.
Future<int?> askKeepResolved(BuildContext context, Settings settings) {
  int? value = settings.keepResolvedMinutes;
  return showDialog<int>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) {
        final minutes = value;
        final valid = minutes != null && minutes >= 0;
        return AlertDialog(
          title: const Text('Keep resolved rows for'),
          content: SizedBox(
            width: Sizes.dialogNarrow,
            child: TextFormField(
              initialValue: '${settings.keepResolvedMinutes}',
              keyboardType: TextInputType.number,
              onChanged: (text) => update(() => value = int.tryParse(text)),
              decoration: InputDecoration(
                labelText: 'Minutes',
                helperText: '0 removes rows immediately.',
                errorText: valid ? null : 'Enter a whole number of minutes, zero or more.',
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            FilledButton(onPressed: valid ? () => Navigator.pop(context, minutes) : null, child: const Text('Keep')),
          ],
        );
      },
    ),
  );
}
