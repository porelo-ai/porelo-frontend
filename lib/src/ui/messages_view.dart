import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/commands.dart';
import '../app/machines.dart';
import '../app/plan_chat.dart';
import '../telemetry/press_binding.dart';
import 'dialog_scroll.dart';
import 'tokens.dart';

/// Asks for the name the person goes by in the chats of [machine]; null where the dialog was left.
Future<String?> askChatName(BuildContext context, Machine machine) => showDialog<String>(
  context: context,
  builder: (_) => ChatNameDialog(machine: machine),
);

/// Says why a chat was not opened, whole.
Future<void> showChatRefused(BuildContext context, ChatRefused refused) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    key: const Key('chat-refused'),
    title: const Text('The chat was not opened'),
    content: SizedBox(
      width: Sizes.dialog,
      child: DialogScroll(child: Text(refused.words)),
    ),
    actions: <Widget>[TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close'))],
  ),
);

/// Asks once for the name a person goes by in every chat of a machine.
class ChatNameDialog extends StatefulWidget {
  /// Constructor taking the machine.
  const ChatNameDialog({required this.machine, super.key});

  /// The machine whose chats the name is for.
  final Machine machine;

  @override
  State<ChatNameDialog> createState() => _ChatNameDialogState();
}

class _ChatNameDialogState extends State<ChatNameDialog> {
  final TextEditingController _person = TextEditingController();

  @override
  void dispose() {
    _person.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final join = joinMessagesCommand(
      person: _person.text.trim(),
      run: () => Navigator.of(context).pop(_person.text.trim()),
    );
    return AlertDialog(
      key: const Key('messages-dialog'),
      title: Text('Chats on ${widget.machine.name}'),
      content: SizedBox(
        width: Sizes.dialog,
        child: DialogScroll(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              TextField(
                key: const Key('join-person'),
                controller: _person,
                autofocus: true,
                inputFormatters: <TextInputFormatter>[_LowerCaseName()],
                decoration: const InputDecoration(
                  labelText: 'Your name in the chat',
                  helperText: 'lower-case letters, digits and . _ = -',
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => onEnter(() {
                  if (join.available) join.run();
                }),
              ),
              if (join.unavailable case final why?)
                Padding(
                  padding: const EdgeInsets.only(top: Space.small),
                  child: Text('Not now: $why', key: const Key('messages-why')),
                ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const Key('messages-close'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: ValueKey<String>(join.id),
          onPressed: join.available ? join.run : null,
          child: Text(join.label),
        ),
      ],
    );
  }
}

class _LowerCaseName extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) =>
      newValue.copyWith(text: newValue.text.toLowerCase());
}
