import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart' show Task;

import '../app/commands.dart' show Command;
import '../app/fleet_model.dart';
import '../app/machine_page.dart';
import '../app/settings.dart';
import '../app/shell_model.dart';
import 'command_menu.dart';
import 'host_held_notice.dart';
import 'machine_details_dialog.dart';
import 'machine_view.dart' show Highlight;
import 'page_explanation.dart';
import 'page_words.dart';
import 'protection_mark.dart';
import 'tokens.dart';
import 'window_size.dart';

/// One machine's page: what waits for the person, how the machine stands with the one thing to do about it, starting
/// work, and apart what takes something away. What it is made of comes in as [page]; nothing is decided here.
class MachinePage extends StatelessWidget {
  /// Constructor taking the page's model and what leads away from it.
  const MachinePage({
    required this.page,
    required this.path,
    this.settings,
    required this.onOpen,
    this.fleet,
    this.onOpenTask,
    this.waiting = const [],
    this.answer,
    this.startWork,
    this.beneath = const [],
    this.highlight,
    this.onShown,
    this.busy = false,
    super.key,
  });

  /// What the page says and offers.
  final MachinePageModel page;

  /// The way back.
  final List<LeafPathStep> path;

  /// Where the page's explanation is kept; null for a page that draws none.
  final Settings? settings;

  /// Opens one of the machine's sections.
  final void Function(MachineSection section) onOpen;

  /// The machine's model, whose holds are lifted from here; null while it is not watched.
  final FleetModel? fleet;

  /// Opens a task a restart stopped.
  final void Function(Task task)? onOpenTask;

  /// Cards that wait for the person beside the model's own.
  final List<Widget> waiting;

  /// What an action from the menu is doing, or what came of it.
  final Widget? answer;

  /// Starts work on the machine, drawn filled where `filled`; null where no work can start.
  final Widget Function({required bool filled})? startWork;

  /// Lists of the machine's that stand on no page of its own.
  final List<Widget> beneath;

  /// The command the finder went to.
  final String? highlight;

  /// Told once the finder's command is on screen.
  final VoidCallback? onShown;

  /// Whether the machine is being asked right now.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final fleet = this.fleet;
    final notices = [
      if (fleet != null)
        ...heldCards(context, fleet: fleet, host: page.name, tasks: page.heldTasks, onOpen: onOpenTask),
      ...waiting,
      for (final notice in page.notices)
        WaitingCard(
          key: ValueKey('machine-notice ${notice.id}'),
          title: notice.title,
          words: notice.words,
          action: switch (notice.action) {
            final command? => OutlinedButton(key: Key(command.id), onPressed: command.run, child: Text(command.label)),
            null => null,
          },
        ),
    ];
    final start = page.signal.standing.canStart ? startWork : null;
    final side = WindowSize.fromContext(context) == WindowSize.compact ? Space.wide : Space.loose;
    // Built whole, never as it scrolls: the finder brings an action far down into view, which must exist for that.
    return SingleChildScrollView(
      key: ValueKey('machine-page ${page.name}'),
      padding: EdgeInsets.symmetric(horizontal: side, vertical: Space.wide),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHead(
            title: page.name,
            titleInAppBar: false,
            path: path,
            pathKeys: const {'My machines': Key('machine-page-back'), 'Machines': Key('machine-page-back')},
            subtitle: page.kind,
            subtitleKey: const Key('machine-kind'),
            beside: [
              IconButton(
                key: const Key('machine-details-open'),
                tooltip: 'Details of this machine',
                icon: Icon(Icons.info_outline, size: Sizes.pageInfo, color: Theme.of(context).colorScheme.primary),
                onPressed: () => openMachineDetails(context, page: page, settings: settings),
              ),
              CommandMenu(
                key: const Key('machine-menu'),
                commands: page.menu,
                tooltip: 'More actions for ${page.name}',
                highlight: highlight,
                onShown: onShown,
              ),
            ],
          ),
          if (settings case final settings?)
            PageExplanation(
              id: 'machine',
              settings: settings,
              parts: pageWords[page.signal.standing == MachineStanding.noPorelo ? 'machineWithoutPorelo' : 'machine']!,
            ),
          ?answer,
          if (notices.isNotEmpty) ...[
            const SizedBox(height: Space.small),
            Text('Waits for you', key: const Key('machine-waits'), style: Theme.of(context).textTheme.titleMedium),
            for (final notice in notices) ...[const SizedBox(height: Space.normal), notice],
          ],
          const SizedBox(height: Space.card),
          _SignalCard(page: page, onOpen: onOpen, busy: busy),
          if (fleet != null) MachineProtections(fleet: fleet, machine: page.name, old: page.figuresAreOld),
          if (start != null) ...[
            const SizedBox(height: Space.card),
            Align(
              alignment: Alignment.centerLeft,
              child: start(
                filled: const {MachineStanding.ready, MachineStanding.readyWithCaveats}.contains(page.signal.standing),
              ),
            ),
          ],
          for (final list in beneath) ...[const SizedBox(height: Space.card), list],
          if (page.adds.isNotEmpty) ...[
            const SizedBox(height: Space.card),
            _ActionCard(
              key: const Key('machine-adds'),
              title: 'Add to this machine',
              rows: page.adds,
              highlight: highlight,
            ),
          ],
          if (page.dangers.isNotEmpty) ...[
            const SizedBox(height: Space.card),
            _ActionCard(
              key: const Key('machine-dangers'),
              title: 'Dangerous actions',
              rows: page.dangers,
              highlight: highlight,
              danger: true,
            ),
          ],
        ],
      ),
    );
  }
}

/// Starts work on a machine, as its page's main action.
class StartWorkButton extends StatelessWidget {
  /// Constructor taking whether it is the page's main action, and what it does.
  const StartWorkButton({required this.filled, required this.onPressed, super.key});

  /// Whether it is drawn as the page's main action.
  final bool filled;

  /// Starts the work.
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    const label = Text('Start work…');
    return filled
        ? FilledButton(key: const Key('machine-start-work'), onPressed: onPressed, child: label)
        : OutlinedButton(key: const Key('machine-start-work'), onPressed: onPressed, child: label);
  }
}

/// Words and their button: beside each other, or the button beneath on a phone.
class _WordsAndAction extends StatelessWidget {
  const _WordsAndAction({required this.words, this.action});

  final Widget words;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final action = this.action;
    if (action == null) return words;
    if (WindowSize.fromContext(context) == WindowSize.compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          words,
          const SizedBox(height: Space.normal),
          action,
        ],
      );
    }
    return LayoutBuilder(
      builder: (context, room) => Row(
        children: [
          Expanded(child: words),
          const SizedBox(width: Space.wide),
          // At the card's end, and where it answers under itself, in no more than half of the card.
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: room.maxWidth * Sizes.cardActionShare),
            child: action,
          ),
        ],
      ),
    );
  }
}

/// Something that waits for the person, with the one thing to do about it.
class WaitingCard extends StatelessWidget {
  /// Constructor taking what waits, why it matters and what to press.
  const WaitingCard({required this.title, required this.words, this.more = const [], this.action, super.key});

  /// What waits.
  final String title;

  /// Why it matters.
  final String words;

  /// What else has to be said of it.
  final List<Widget> more;

  /// What to press, where there is something.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.card, vertical: Space.wide),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(Radii.medium),
      ),
      child: _WordsAndAction(
        words: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: theme.textTheme.titleMedium),
            Text(words, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
            ...more,
          ],
        ),
        action: action,
      ),
    );
  }
}

class _SignalCard extends StatelessWidget {
  const _SignalCard({required this.page, required this.onOpen, required this.busy});

  final MachinePageModel page;
  final void Function(MachineSection section) onOpen;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final signal = page.signal;
    // While the machine is asked something nothing else is asked of it; what only opens another page still does.
    final command = signal.action;
    final press =
        command == null ||
            !command.available ||
            busy && (command.id == 'signal.check' || command.id.startsWith('organization.connect/'))
        ? null
        : command.run;
    final label = Text(command?.label ?? '');
    const key = Key('machine-signal-action');
    final muted = theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant);
    return Container(
      key: const Key('machine-signal'),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(Radii.medium),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(Space.card),
            child: _WordsAndAction(
              words: Row(
                children: [
                  _Mark(signal),
                  const SizedBox(width: Space.wide),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          signal.title,
                          key: const Key('machine-signal-title'),
                          style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w500),
                        ),
                        Text(signal.words, key: const Key('machine-signal-words'), style: muted),
                        for (final note in signal.notes)
                          Text(note.words, key: Key('machine-note ${note.id}'), style: muted),
                      ],
                    ),
                  ),
                ],
              ),
              action: command == null && signal.more.isEmpty
                  ? null
                  : Wrap(
                      spacing: Space.small,
                      runSpacing: Space.small,
                      alignment: WrapAlignment.end,
                      children: [
                        for (final command in signal.more)
                          OutlinedButton(key: Key(command.id), onPressed: command.run, child: Text(command.label)),
                        // Found by its command too, as every other action is.
                        if (command != null)
                          KeyedSubtree(
                            key: Key(command.id),
                            child: signal.filled
                                ? FilledButton(key: key, onPressed: press, child: label)
                                : OutlinedButton(key: key, onPressed: press, child: label),
                          ),
                      ],
                    ),
            ),
          ),
          if (page.steps.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.card, 0, Space.card, Space.small),
              child: Column(children: [for (final step in page.steps) _Step(step)]),
            ),
          if (page.figures.isNotEmpty) ...[
            if (page.figuresAreOld)
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.card, 0, Space.card, Space.normal),
                child: Text(
                  'Last known. It may have changed since.',
                  key: const Key('machine-figures-old'),
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
            const Divider(height: Sizes.divider),
            _Figures(figures: page.figures, onOpen: onOpen),
          ],
        ],
      ),
    );
  }
}

/// How the machine stands as a round mark; its words stand beside it, so it is read out no second time.
class _Mark extends StatelessWidget {
  const _Mark(this.signal);

  final MachineSignal signal;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tones = StateColours.of(scheme);
    final behind = StateColours.behindMark(scheme);
    final (ground, ink) = switch (signal.tone) {
      MachineTone.good => (behind.good, tones.working),
      MachineTone.waits => (behind.waits, tones.waiting),
      MachineTone.bad => (behind.bad, scheme.error),
      MachineTone.unknown => (behind.unknown, scheme.onSurfaceVariant),
    };
    return ExcludeSemantics(
      child: Container(
        width: Sizes.signalMark,
        height: Sizes.signalMark,
        decoration: BoxDecoration(color: ground, shape: BoxShape.circle),
        child: Icon(
          switch (signal.standing) {
            MachineStanding.ready || MachineStanding.readyWithCaveats => Icons.check,
            MachineStanding.held => Icons.pause,
            MachineStanding.vaultShut || MachineStanding.noVault => Icons.lock_outline,
            MachineStanding.preparing => Icons.hourglass_top,
            MachineStanding.notSetUp || MachineStanding.noProject || MachineStanding.noPorelo => Icons.more_horiz,
            MachineStanding.notRead || MachineStanding.beingChecked => Icons.more_horiz,
            MachineStanding.notChecked => Icons.question_mark,
            MachineStanding.notConnected => Icons.link_off,
            MachineStanding.connected => Icons.link,
            MachineStanding.cannotRun ||
            MachineStanding.incompatible ||
            MachineStanding.preparationStopped => Icons.priority_high,
            MachineStanding.notAnswering || MachineStanding.notReachableHere => Icons.close,
          },
          size: Sizes.signalIcon,
          color: ink,
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step(this.step);

  final MachineStep step;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tones = StateColours.of(scheme);
    final (icon, color) = switch (step) {
      (done: true, state: _, words: _) => (Icons.check, tones.working),
      (done: null, state: _, words: _) => (Icons.more_horiz, scheme.onSurfaceVariant),
      (done: false, state: 'refused', words: _) => (Icons.close, scheme.error),
      _ => (Icons.hourglass_top, tones.waiting),
    };
    return Column(
      children: [
        const Divider(height: Sizes.divider),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.small),
          child: Row(
            children: [
              ExcludeSemantics(
                child: Icon(icon, size: Sizes.stepMark, color: color),
              ),
              const SizedBox(width: Space.normal),
              Expanded(
                child: Text(
                  step.words,
                  style: theme.textTheme.bodyMedium?.copyWith(fontWeight: step.done == false ? FontWeight.w600 : null),
                ),
              ),
              const SizedBox(width: Space.normal),
              Text(step.state, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
            ],
          ),
        ),
      ],
    );
  }
}

/// The figures beside each other, or one under the other on a phone; each leads to the page it is of.
class _Figures extends StatelessWidget {
  const _Figures({required this.figures, required this.onOpen});

  final List<MachineFigure> figures;
  final void Function(MachineSection section) onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final phone = WindowSize.fromContext(context) == WindowSize.compact;
    Widget link(MachineFigure figure, Widget child) => InkWell(
      key: ValueKey('machine-figure ${figure.section.name}'),
      onTap: () => onOpen(figure.section),
      child: Semantics(
        link: true,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: phone ? Space.wide : Space.card, vertical: Space.normal),
          child: child,
        ),
      ),
    );
    Widget value(MachineFigure figure, CrossAxisAlignment side) => Column(
      crossAxisAlignment: side,
      children: [
        Text(
          figure.value,
          style: theme.textTheme.titleLarge?.copyWith(fontSize: theme.textTheme.titleMedium?.fontSize),
        ),
        Text(figure.detail, style: muted),
      ],
    );
    if (phone) {
      return Column(
        children: [
          for (final (index, figure) in figures.indexed) ...[
            if (index > 0) const Divider(height: Sizes.divider),
            link(
              figure,
              Row(
                children: [
                  Text(figure.label, style: muted),
                  const SizedBox(width: Space.normal),
                  Expanded(child: value(figure, CrossAxisAlignment.end)),
                ],
              ),
            ),
          ],
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final figure in figures)
          Expanded(
            child: link(
              figure,
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(figure.label, style: muted),
                  value(figure, CrossAxisAlignment.start),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Actions of the machine, each with its words beside its button; one that cannot be done now says why.
class _ActionCard extends StatelessWidget {
  const _ActionCard({required this.title, required this.rows, required this.highlight, this.danger = false, super.key});

  final String title;
  final List<({Command command, String title, String words, String button})> rows;
  final String? highlight;

  /// Whether they take something away.
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final small = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: danger ? scheme.error : scheme.outlineVariant),
        borderRadius: BorderRadius.circular(Radii.medium),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.card, vertical: Space.wide),
            child: Text(title, style: theme.textTheme.titleMedium?.copyWith(color: danger ? scheme.error : null)),
          ),
          for (final (:command, :title, :words, :button) in rows) ...[
            const Divider(height: Sizes.divider),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.card, vertical: Space.normal),
              child: _WordsAndAction(
                words: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleSmall),
                    Text(words, style: small),
                    if (command.unavailable case final why?) Text('Not from here now: $why', style: small),
                  ],
                ),
                action: Highlight(
                  active: command.id == highlight,
                  child: OutlinedButton(
                    key: Key(command.id),
                    style: danger
                        ? OutlinedButton.styleFrom(
                            foregroundColor: scheme.error,
                            side: command.available ? BorderSide(color: scheme.error) : null,
                          )
                        : null,
                    onPressed: command.available ? command.run : null,
                    child: Text(button),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
