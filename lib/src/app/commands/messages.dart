import 'package:flutter/foundation.dart';

import '../settings/messages.dart';
import 'command.dart';

/// Goes on to the chat as the person whose name was entered.
Command joinMessagesCommand({required String person, required VoidCallback run}) => Command(
  id: 'join-it',
  label: 'Open chat',
  group: 'Messages',
  home: Home.messagesDialog,
  unavailable: person.isEmpty
      ? 'enter your name in the chat'
      : MessageSettings.isChatName(person)
      ? null
      : 'a name has only lower-case letters, digits and . _ = -',
  run: run,
);
