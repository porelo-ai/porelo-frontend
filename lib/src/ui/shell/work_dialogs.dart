import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../../app/hand_in.dart';
import '../../app/machines.dart';
import '../dialog_scroll.dart';
import '../protected_words.dart';
import '../tokens.dart';
import '../words_dialog.dart';

/// Asks which of [files] to take back from [task], by name; null where none is chosen.
Future<String?> askWhichFileToTakeBack(
  BuildContext context,
  Task task,
  List<HandedFile> files, {
  TaskProtection? protection,
}) => showDialog<String>(
  context: context,
  builder: (asked) => SimpleDialog(
    title: ProtectedWords('Take a file back from ${task.shown}', protection: protection),
    children: <Widget>[
      for (final file in files)
        SimpleDialogOption(
          key: Key('take back ${file.name}'),
          onPressed: () => Navigator.of(asked).pop(file.name),
          child: Text('${file.name}, ${HandingIn.inWords(file.bytes)}, ${handedInHow(file)}'),
        ),
    ],
  ),
);

/// Asks for a person's own words for the inbox of [task]'s agent; null where none were given.
Future<String?> askWordsForTheInbox(BuildContext context, Task task, {TaskProtection? protection}) => askForWords(
  context,
  title: 'Write to the agent of ${task.shown}',
  explain:
      'It goes straight into its inbox, where its agent reads it, marked as written by a person. '
      'It never leaves this machine, so it is neither signed nor filtered.',
  label: 'What you want it to know',
  confirm: 'Put it in its inbox',
  required: true,
  protection: protection,
);

/// Shows [command], which the refusal of a key names, and asks whether to run it in a terminal on [machine].
Future<bool?> askToStartTheRefusedKeyCommand(BuildContext context, Machine machine, List<String> command) =>
    showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('A terminal on ${machine.name}'),
        content: SizedBox(
          width: Sizes.dialog,
          child: DialogScroll(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text('This runs on the machine, in a terminal here, once you start it:'),
                const SizedBox(height: Space.small),
                SelectableText(
                  command.join(' '),
                  key: const Key('refused-key-command'),
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              ],
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Not now')),
          FilledButton(
            key: const Key('refused-key-start'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Start it'),
          ),
        ],
      ),
    );
