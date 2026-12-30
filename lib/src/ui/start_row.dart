import 'package:material_ui/material_ui.dart';

import '../app/fleet_model.dart';
import '../app/task_starts.dart';
import 'expandable_list_row.dart' show StateChip;
import 'tokens.dart';
import 'window_size.dart';

/// The row of a start among the tasks: what it does and how far it is, with *Stop*; what it waits for; or why it needs
/// the person, with the button that puts it right where there is one.
class StartRowView extends StatelessWidget {
  /// Constructor taking the row and what its button does.
  const StartRowView({
    required this.row,
    required this.onStop,
    required this.onRepair,
    this.stopping = false,
    this.namesMachine = true,
    super.key,
  });

  /// What it says.
  final StartRow row;

  /// Ends the start.
  final VoidCallback onStop;

  /// Opens what puts it right.
  final VoidCallback onRepair;

  /// Whether its stop was asked for and not answered yet.
  final bool stopping;

  /// Whether the row names its machine: not on the page of that machine alone.
  final bool namesMachine;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final answers = row.fleet.reachability == Reachability.connected;
    final button = switch ((row.phase, row.start, row.repair)) {
      (StartPhase.starting, _?, _) => OutlinedButton(
        key: ValueKey<String>('start-stop ${row.id}'),
        onPressed: stopping || !answers ? null : onStop,
        child: const Text('Stop'),
      ),
      (StartPhase.needsYou, _, final repair?) => OutlinedButton(
        key: ValueKey<String>('start-repair ${row.id}'),
        onPressed: answers ? onRepair : null,
        child: Text(repair.words),
      ),
      _ => null,
    };
    final chip = StateChip(
      row.phase.words,
      key: ValueKey<String>('start-state ${row.id}'),
      toneWords: switch (row.phase) {
        StartPhase.starting => 'needs you',
        StartPhase.waiting => 'stopped',
        StartPhase.needsYou => 'waiting',
      },
    );
    // Why it needs somebody names the agent and the machine itself.
    final line = row.phase == StartPhase.needsYou
        ? '${row.project} · ${row.words}'
        : [row.project, if (row.agent.isNotEmpty) row.agent, if (namesMachine) row.machine.name, row.words].join(' · ');
    return LayoutBuilder(
      builder: (context, constraints) {
        final beside =
            WindowSize.chipBeside(constraints.maxWidth) && WindowSize.fromContext(context) != WindowSize.compact;
        return Padding(
          key: ValueKey<String>('start-row ${row.machine.name} ${row.id}'),
          padding: const EdgeInsets.symmetric(vertical: Space.small),
          child: Row(
            children: <Widget>[
              const Padding(
                padding: EdgeInsets.only(right: Space.normal),
                child: Icon(Icons.terminal, size: Sizes.rowIcon),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(row.title, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                    Text(line, key: ValueKey<String>('start-line ${row.id}'), style: text.bodySmall),
                    if (row.phase == StartPhase.starting)
                      if (row.start case final start?)
                        Padding(
                          padding: const EdgeInsets.only(top: Space.tight),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: Sizes.startBarWidest),
                            child: LinearProgressIndicator(
                              key: ValueKey<String>('start-progress ${row.id}'),
                              value: start.progress,
                              minHeight: Sizes.startBar,
                              borderRadius: BorderRadius.circular(Sizes.startBarRound),
                              backgroundColor: scheme.outlineVariant,
                              semanticsLabel: 'How much of the start of ${row.title} is done',
                            ),
                          ),
                        ),
                    if (!beside)
                      Wrap(
                        spacing: Space.small,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [chip, ?button],
                      ),
                  ],
                ),
              ),
              if (beside) ...[
                const SizedBox(width: Space.small),
                chip,
                SizedBox(
                  width: Sizes.rowButton,
                  child: Align(alignment: AlignmentDirectional.centerEnd, child: button),
                ),
                // Where a task's row has its arrow and its menu, so states and buttons stand under each other.
                const SizedBox(width: Sizes.rowEnd),
              ],
            ],
          ),
        );
      },
    );
  }
}
