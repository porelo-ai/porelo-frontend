import 'package:material_ui/material_ui.dart';

import '../words_dialog.dart' show askForWords;
import '../tokens.dart';

/// Says why the trial that stands is not used; answers whether to stop and remove it, offered only where [canEnd].
Future<bool> askToEndTheTrial(BuildContext context, String words, {required bool canEnd}) async {
  final end = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('The trial is not used'),
      content: SizedBox(
        width: Sizes.dialog,
        child: Text(words, key: const Key('trial-refused')),
      ),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Not now')),
        if (canEnd)
          FilledButton(
            key: const Key('trial-refused-end'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Stop and remove it'),
          ),
      ],
    ),
  );
  return end == true;
}

/// Asks why the request is dropped, for the agent of the task it came from; null where the person cancelled.
Future<String?> askWhyToDrop(BuildContext context) => askForWords(
  context,
  title: 'Drop the request',
  explain:
      'The work stays in the mirror; only the request is gone. The task it came from is told '
      'in its inbox, with your words when you give them, so its agent knows why.',
  label: 'Why, for its agent (optional)',
  confirm: 'Drop it',
);
