import 'package:porelo_frontend/client.dart';

import 'shown_address.dart' show withoutAddressSecrets;
import 'shown_text.dart' show lineWhole;

/// How [heldMessageWho] names the task [message] is held for.
String _taskNamed(HeldMessage message, {Task? task, String? called}) {
  String shown(String name) => lineWhole(withoutAddressSecrets(name));
  return task == null
      ? 'task ${shown(called ?? taskNameShown([message.task]))}'
      : 'task ${shown(task.shownInItsProject)} of ${shown(task.project)}';
}

/// The words [heldMessageWho] names the task of this machine with that wrote [message], from [tasks] or as [called], and
/// its peer where that is the one; null where the machine says of no task of its own that it wrote it.
String? heldMessageSender(HeldMessage message, {required Iterable<Task> tasks, String? called}) =>
    message.sender == null || message.role == 'ROLE_USER'
    ? null
    : message.direction == 'in'
    ? lineWhole(withoutAddressSecrets(message.peer))
    : _taskNamed(message, task: tasks.where((each) => each.name == message.task).firstOrNull, called: called);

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
  final from = _taskNamed(message, task: knownTask, called: called);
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
