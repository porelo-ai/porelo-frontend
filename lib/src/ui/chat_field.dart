import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/chat_choice.dart';
import 'start_parts.dart';
import 'tokens.dart';

/// The field a chat is named in, with the project's chats to pick from under it.
class ChatField extends StatefulWidget {
  /// Constructor taking the choice it shows.
  const ChatField({required this.choice, super.key});

  /// What was chosen, and what can be.
  final ChatChoice choice;

  @override
  State<ChatField> createState() => _ChatFieldState();
}

class _ChatFieldState extends State<ChatField> {
  late final TextEditingController _chat = TextEditingController(text: widget.choice.chat);

  /// The refusal shown last, brought into sight once each.
  String? _problem;

  @override
  void initState() {
    super.initState();
    _problem = widget.choice.chatProblem;
  }

  @override
  void didUpdateWidget(ChatField old) {
    super.didUpdateWidget(old);
    final problem = widget.choice.chatProblem;
    if (problem == _problem) return;
    _problem = problem;
    if (problem != null) WidgetsBinding.instance.addPostFrameCallback((_) => _bringIntoSight());
  }

  /// A refusal takes more room than the words it replaces, and would be cut off at the edge of a list that scrolls.
  void _bringIntoSight() {
    if (!mounted) return;
    unawaited(Scrollable.ensureVisible(context, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd));
  }

  @override
  void dispose() {
    _chat.dispose();
    super.dispose();
  }

  /// The field's text, showing a chat picked or emptied elsewhere, but never replacing what is being typed.
  TextEditingController _shown(String chat) {
    if (_chat.text.trim() != chat) {
      _chat.value = TextEditingValue(
        text: chat,
        selection: TextSelection.collapsed(offset: chat.length),
      );
    }
    return _chat;
  }

  @override
  Widget build(BuildContext context) {
    final choice = widget.choice;
    final theme = Theme.of(context);
    final why = choice.chatLocked;
    final locked = why != null;
    final problem = choice.chatProblem;
    final there = locked ? const <String>[] : choice.chatsThere;
    return LabelledField(
      label: 'Chat',
      child: LayoutBuilder(
        builder: (context, room) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            DropDown(
              width: room.maxWidth,
              field: (context, toggle, {required open}) => TextField(
                key: const Key('start-chat'),
                controller: _shown(choice.chat),
                enabled: !locked,
                decoration: InputDecoration(
                  border: const OutlineInputBorder(),
                  errorMaxLines: 12,
                  errorText: problem,
                  suffixIcon: there.isEmpty
                      ? null
                      : IconButton(
                          key: const Key('start-chats'),
                          tooltip: 'Choose a chat',
                          icon: Icon(open ? Icons.arrow_drop_up : Icons.arrow_drop_down),
                          onPressed: toggle,
                        ),
                ),
                onChanged: choice.talkIn,
              ),
              list: (context, close) => ListView(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                children: <Widget>[
                  for (final each in there)
                    ListTile(
                      key: ValueKey<String>('start-chat $each'),
                      dense: true,
                      selected: each == choice.chat,
                      selectedColor: theme.colorScheme.onSurface,
                      selectedTileColor: theme.colorScheme.primaryContainer.withValues(alpha: Opacities.chosenRow),
                      title: Text(each),
                      onTap: () {
                        close();
                        choice.talkIn(each);
                      },
                    ),
                ],
              ),
            ),
            if (problem == null)
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.fieldGroup, Space.tight, Space.fieldGroup, 0),
                child: Text(
                  why ??
                      'Tasks of this project on this machine that are started with the same name talk in one chat. '
                          'Left empty, the task works on its own.',
                  style: theme.textTheme.bodySmall!.copyWith(
                    color: locked ? theme.disabledColor : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
