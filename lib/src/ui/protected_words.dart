import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart' show RecordedProtection, Task;

import '../app/fleet_model.dart';
import '../app/protections.dart';
import 'protection_mark.dart';
import 'tokens.dart';

/// What the sign beside a task's name reads, from its machine's list as it is now.
class TaskProtection {
  /// The task a test finds in the list of [fleet], the model of [machine]; null where that is not watched.
  const TaskProtection({required this.fleet, required this.machine, required bool Function(Task task) this._isIt})
    : _recorded = null;

  /// The task whose container is [name].
  TaskProtection.named(String name, {required this.fleet, required this.machine})
    : _isIt = ((task) => task.name == name),
      _recorded = null;

  /// What was recorded of the task a message came from, whatever its machine lists now.
  const TaskProtection.recorded(RecordedProtection this._recorded, {required this.fleet, required this.machine})
    : _isIt = null;

  /// The machine's model.
  final FleetModel? fleet;

  /// The machine's name as the window shows it.
  final String machine;

  // Whether a listed task is the one meant; null where the protection was recorded.
  final bool Function(Task task)? _isIt;

  final RecordedProtection? _recorded;

  /// What is said of the task now; not known where the machine does not list it.
  OwnProtection get own => switch ((_recorded, _isIt)) {
    (final said?, _) => OwnProtection.recorded(said),
    (_, final isIt?) => OwnProtection.ofListed(fleet?.tasks.where(isIt).firstOrNull),
    _ => const OwnProtection.unknown(),
  };

  /// Whether there is anything to say, of the task or of its machine.
  bool get lacks => own.words != null || missingProtections(fleet?.capabilities).isNotEmpty;

  /// The sign alone, with the words as its tooltip.
  Widget get sign => ProtectionMark.sign(fleet: fleet, machine: machine, own: own);
}

/// Words that name a task, such as a dialog's title, with the sign of what the task lacks beside its name.
///
/// Plain words where it lacks nothing.
class ProtectedWords extends StatelessWidget {
  /// Constructor taking the words, whose sign stands behind [after] in them, or at their end.
  const ProtectedWords(
    this.words, {
    required this.protection,
    this.after,
    this.style,
    this.maxLines,
    this.overflow,
    this.textKey,
    super.key,
  });

  /// The words.
  final String words;

  /// What the sign reads; null where no task is named.
  final TaskProtection? protection;

  /// The part of [words] that names the task; null, and one that is not in them, puts the sign at the end.
  final String? after;

  /// The words' style, where not the one around them.
  final TextStyle? style;

  /// The limit of lines.
  final int? maxLines;

  /// What becomes of words beyond it.
  final TextOverflow? overflow;

  /// The words' key for automation.
  final Key? textKey;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([protection?.fleet]),
    builder: (context, _) {
      final protection = this.protection;
      if (protection == null || !protection.lacks) {
        return Text(words, key: textKey, style: style, maxLines: maxLines, overflow: overflow);
      }
      final name = after ?? words;
      final at = words.indexOf(name);
      final end = at < 0 ? words.length : at + name.length;
      return Text.rich(
        key: textKey,
        TextSpan(
          children: [
            TextSpan(text: words.substring(0, end)),
            WidgetSpan(alignment: PlaceholderAlignment.middle, child: protection.sign),
            TextSpan(text: words.substring(end)),
          ],
        ),
        style: style,
        maxLines: maxLines,
        overflow: overflow,
      );
    },
  );
}

/// Under a sentence that names several tasks of one machine: each weaker one by its name with its sentences, then what
/// the machine lacks. Draws nothing where neither lacks any.
class WeakerTasks extends StatelessWidget {
  /// Constructor taking the machine's model and name, and the tasks the sentence names.
  const WeakerTasks({required this.fleet, required this.machine, required this.tasks, super.key});

  /// The machine's model; null where it is not watched.
  final FleetModel? fleet;

  /// The machine's name as the window shows it.
  final String machine;

  /// The tasks, each as a person calls it, with what is said of it.
  final Iterable<({String shown, OwnProtection own})> tasks;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final (:shown, :own) in tasks)
        if (own.words != null)
          Padding(
            padding: const EdgeInsets.only(top: Space.small),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(shown, style: Theme.of(context).textTheme.bodySmall),
                // The machine's own words follow once, below every task.
                ProtectionMark(fleet: null, machine: machine, own: own),
              ],
            ),
          ),
      ProtectionMark(
        fleet: fleet,
        machine: machine,
        padding: const EdgeInsets.only(top: Space.tight),
      ),
    ],
  );
}
