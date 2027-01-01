import 'package:porelo_block/shown_text.dart';

/// What a task is called that carries no name a person can read.
const taskWithoutAName = 'Task without a name';

/// The most characters of a task's name shown.
const mostTaskNameCharacters = 200;

/// The name of a key certified ahead of its task, alone or as the end of the container made with it.
final _certifiedAhead = RegExp(r'^(?:porelo[-_](?:.+[-_])?)?ahead-[0-9a-f]{8}$');

/// What a person is shown as a task's name: the first of [choices] that holds anything, written out and bounded on one
/// line, and [taskWithoutAName] where that is the own name of a key certified ahead or none holds anything. **Never what
/// a call takes.**
String taskNameShown(Iterable<String?> choices) {
  final name = choices.where((each) => each != null && each.trim().isNotEmpty).firstOrNull?.trim();
  return name == null || _certifiedAhead.hasMatch(name)
      ? taskWithoutAName
      : lineShownWithin(name, mostTaskNameCharacters);
}
