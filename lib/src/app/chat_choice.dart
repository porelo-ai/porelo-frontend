import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/client.dart' show Task;

import 'plan_chat.dart' show chatNameProblem;

/// The choice of the chat that started tasks talk in: a name typed, or one of the chats the project's tasks are in.
mixin ChatChoice on ChangeNotifier {
  /// The chat the task is to talk in, as the person picked or typed it; empty for none.
  String chat = '';

  /// Whether the task can talk in a chat.
  bool get offersChats;

  /// Whether the project's tasks take part in no chat, whatever a start names.
  bool get takesNoChat;

  /// Why the chat cannot be chosen now, in words, or null where it can.
  String? get chatLocked => takesNoChat ? 'This project is offline: its tasks take part in no chat.' : null;

  /// The project whose chats can be named.
  @protected
  String? get chatsOf;

  /// The tasks the machine listed.
  @protected
  Iterable<Task> get tasksListed;

  /// The chat the start names, or null for none.
  String? get chatNamed => chat.isEmpty || takesNoChat || !offersChats ? null : chat;

  /// Why the chat cannot be the task's, or null.
  String? get chatProblem => switch (chatNamed) {
    final name? => chatNameProblem(name),
    null => null,
  };

  /// The chats a person can name that tasks of the project on the machine are in, stopped ones too, by name.
  List<String> get chatsThere => <String>{
    for (final task in tasksListed)
      if (task.project == chatsOf)
        if (task.conversation case final name? when chatNameProblem(name) == null) name,
  }.toList()..sort();

  /// Takes [name] as the chat's.
  void talkIn(String name) {
    chat = name.trim();
    notifyListeners();
  }
}
