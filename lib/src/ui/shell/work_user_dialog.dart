import 'package:flutter/material.dart';

import '../../app/settings.dart';
import '../tokens.dart';

/// The user new machines run work as, checked as it is typed.
class WorkUserDialog extends StatefulWidget {
  /// Constructor taking the user now set.
  const WorkUserDialog({required this.current, super.key});

  /// The user now set.
  final String current;

  @override
  State<WorkUserDialog> createState() => _WorkUserDialogState();
}

class _WorkUserDialogState extends State<WorkUserDialog> {
  late final _name = TextEditingController(text: widget.current);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final valid = Settings.isUserName(_name.text.trim());
    return AlertDialog(
      title: const Text('New machines run work as'),
      content: SizedBox(
        width: Sizes.dialogNarrow,
        child: TextField(
          key: const Key('work-user'),
          controller: _name,
          autofocus: true,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: 'User',
            helperText:
                "Created on a new machine by Porelo's setup script. Machines already set up "
                'keep theirs.',
            errorText: valid ? null : 'Lower-case letters, digits, _ and -, starting with a letter',
            border: const OutlineInputBorder(),
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(
          key: const Key('work-user-save'),
          onPressed: valid ? () => Navigator.of(context).pop(_name.text.trim()) : null,
          child: const Text('Keep it'),
        ),
      ],
    );
  }
}
