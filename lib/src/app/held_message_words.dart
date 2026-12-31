import 'package:porelo_frontend/client.dart';

import 'shown_address.dart' show withoutAddressSecrets;
import 'shown_text.dart' show lineWhole;

/// The message's participants, using only its own machine's task and agent lists; [called] is what a person calls its
/// task where the list does not hold it.
String heldMessageWho(
  HeldMessage message, {
  Task? task,
  String? called,
  List<Agent> agents = const [],
  String? direction,
  String? peer,
  bool dialog = false,
}) {
  String shown(String name) => lineWhole(withoutAddressSecrets(name));
  final knownTask = task?.name == message.task ? task : null;
  final from = knownTask == null
      ? 'task ${shown(called ?? taskNameShown([message.task]))}'
      : 'task ${shown(knownTask.shownInItsProject)} of ${shown(knownTask.project)}';
  final way = direction ?? message.direction;
  final known = knownTask == null ? null : agents.where((each) => each.name == knownTask.agent).firstOrNull;
  final agent = knownTask == null || knownTask.agent.isEmpty
      ? (way == 'in' ? 'the agent' : 'The agent')
      : shown(known == null || known.label.isEmpty ? knownTask.agent : known.label);
  final other = shown(peer ?? message.peer);
  if (way == 'in') return '$other sent this to $agent in $from${dialog ? '.' : ''}';
  final kind = message.kind.isEmpty ? 'A message' : 'A ${shown(message.kind)}';
  if (way != 'out') return '$kind from $from${other.isEmpty ? '' : ' with $other'}';
  // Personal words must never acquire the task agent's authorship.
  if (message.role == 'ROLE_USER') {
    return '$kind you wrote, going out through $from${other.isEmpty ? '' : ' to $other'}';
  }
  return dialog ? '$agent in $from wants to send this to $other.' : '$agent in $from wants to write to $other';
}
