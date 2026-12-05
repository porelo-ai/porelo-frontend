import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'command.dart';

/// Removes an account from its room after confirmation on the member's own row.
Command removeMessageMemberCommand(
  String person, {
  required bool supported,
  required bool busy,
  required VoidCallback run,
}) => Command(
  id: 'member-remove $person',
  label: 'Remove',
  group: 'Messages',
  home: Home.messagesDialog,
  unavailable: !supported
      ? 'this Porelo cannot remove an account from the room yet'
      : busy
      ? 'the machine is still answering'
      : null,
  run: run,
);

/// Lets a named person join the room after an explicit request.
Command joinMessagesCommand({
  required String person,
  required bool busy,
  required VoidCallback run,
  bool nobodyAdmitted = false,
  bool choosing = false,
}) => Command(
  id: 'join-it',
  label: 'Join',
  group: 'Messages',
  home: Home.messagesDialog,
  unavailable: busy
      ? 'the machine is still answering'
      : nobodyAdmitted
      ? 'the room admits nobody yet'
      : person.trim().isEmpty && choosing
      ? 'choose whom to join as'
      : person.trim().isEmpty
      ? 'enter your name in the chat'
      : null,
  run: run,
);

/// Replaces the chosen account's password after an explicit request.
Command newMessagePasswordCommand({required bool busy, required VoidCallback run}) => Command(
  id: 'join-reset',
  label: 'New password',
  group: 'Messages',
  home: Home.messagesDialog,
  unavailable: busy ? 'the machine is still answering' : null,
  run: run,
);
