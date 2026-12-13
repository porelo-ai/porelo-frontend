import 'package:flutter/material.dart';
import 'package:porelo_frontend/client.dart';

import '../app/installation.dart';
import '../app/installation_commands.dart';
import '../app/installation_run.dart';
import '../app/machines.dart';
import 'expandable_list_row.dart';
import 'filtered_list_section.dart';
import 'tokens.dart';

/// What one machine carries of Porelo: its installation, each feature as it stands, and the console line for each
/// change.
///
/// **An answer that could not be read is said as unread, never as absent**: the whole page when porelo could not
/// answer, and one feature when only its record could not be read.
class InstallationPage extends StatelessWidget {
  /// The page of [machine]'s [installation] under [head].
  const InstallationPage({
    required this.machine,
    required this.installation,
    required this.head,
    required this.onReadAgain,
    this.person,
    this.run,
    this.onAct,
    this.onGo,
    this.onRestartDistribution,
    super.key,
  });

  /// The machine whose installation is shown.
  final Machine machine;

  /// What its porelo said.
  final MachineInstallation installation;

  /// Where the page sits.
  final LeafHead head;

  /// Reads it again.
  final VoidCallback onReadAgain;

  /// The login of the person who works on the machine, for the step to the full local installation; null where it is
  /// not known here, as for a WSL distribution.
  final String? person;

  /// The run of the machine's installation entry, where one was asked or is going.
  final InstallationRun? run;

  /// Asks the plan of an action, which shows before anything runs; null where nothing here runs the machine's entry.
  final void Function(InstallationAction action)? onAct;

  /// Starts the planned action, with the administrator's password where the machine's way in needs it.
  final void Function(String? password)? onGo;

  /// Restarts a WSL distribution after the step to the full installation, after its own question.
  final VoidCallback? onRestartDistribution;

  /// Whether a change may be asked now: nothing is going on, and the machine's entry is reached from here.
  bool get _canAct => onAct != null && !(run?.busy ?? false) && run?.phase != InstallationRunPhase.planned;

  Future<void> _act(BuildContext context, InstallationAction action) async {
    if (action is RemoveFeature && action.feature == 'filter' && !action.unsafeConfirmed) {
      final sure = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          key: const Key('filter-removal-warning'),
          title: const Text('Take out the message filter?'),
          content: const Text(filterRemovalWarning),
          actions: <Widget>[
            TextButton(
              key: const Key('filter-keep'),
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Keep the filter'),
            ),
            TextButton(
              key: const Key('filter-take-out'),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Take it out anyway'),
            ),
          ],
        ),
      );
      if (sure != true || !context.mounted) return;
      return onAct?.call(const RemoveFeature('filter', unsafeConfirmed: true));
    }
    onAct?.call(action);
  }

  @override
  Widget build(BuildContext context) {
    final said = installation.said;
    final features = said == null
        ? const <Feature>[]
        : [
            for (final name in featureOrder)
              said.features.where((each) => each.name == name).firstOrNull ??
                  Feature(name: name, state: FeatureState.unread, reason: 'Porelo did not name it.'),
          ];
    return SingleChildScrollView(
      padding: const EdgeInsets.all(Space.normal),
      child: FilteredListSection(
        key: ValueKey<String>(head.id),
        storageId: head.id,
        title: 'Installation',
        leaf: true,
        collapsible: false,
        path: head.path,
        pathKey: head.pathKey,
        search: head.filter,
        searchHint: 'Filter the features',
        read: said != null,
        busy: installation.busy,
        problem: installation.problem == null ? null : 'Could not read what is installed. ${installation.problem}',
        staleRows: head.stale,
        subtitle: said == null ? null : installationTitle(said.kind),
        actions: <Widget>[
          OutlinedButton(
            key: const Key('installation-read-again'),
            onPressed: installation.busy ? null : onReadAgain,
            child: const Text('Read again'),
          ),
        ],
        beforeRows: <Widget>[
          ...head.notices,
          if (run case final shown? when shown.phase != InstallationRunPhase.idle)
            _RunPanel(
              key: ValueKey<String>('installation-run ${machine.name}'),
              run: shown,
              machine: machine,
              onGo: onGo,
              onRestartDistribution: onRestartDistribution,
            ),
          if (said != null) ..._kind(context, said, features),
        ],
        emptyWords: 'Porelo named no feature.',
        rows: <FilteredRow>[
          for (final feature in features)
            (
              words: '${featureTitle(feature.name)} ${feature.name} ${_stateWords(feature)}',
              child: _FeatureRow(
                machine: machine,
                kind: said!.kind,
                feature: feature,
                changing: _changing(features),
                onAct: _canAct ? (action) => _act(context, action) : null,
              ),
            ),
        ],
      ),
    );
  }

  /// Whether a run changes the installation now, when no other change is offered.
  static bool _changing(List<Feature> features) =>
      features.any((each) => each.state == FeatureState.installing || each.state == FeatureState.removing);

  List<Widget> _kind(BuildContext context, Installation said, List<Feature> features) {
    final kind = said.kind;
    // The step to the full installation is porelo's own: its sentence and its command, so every part of Porelo that
    // names it says the same.
    final login = person?.trim() ?? '';
    final full = kind == InstallationKind.minimal && !_changing(features) ? said : null;
    final step = !_changing(features) && kind == InstallationKind.local && offersTheStep(machine)
        ? const MinimalInstallation()
        : null;
    final noneInstalled = features.every((each) => each.state == FeatureState.absent);
    return <Widget>[
      Text(installationTitle(kind), key: const Key('installation-kind'), style: Theme.of(context).textTheme.titleSmall),
      if (kind == InstallationKind.minimal)
        Padding(
          padding: const EdgeInsets.only(top: Space.tight),
          child: Text(
            noneInstalled
                ? 'No feature is installed. Chat and plans need the full installation.'
                : 'Chat and plans need the full installation.',
            key: const Key('installation-minimal-words'),
          ),
        ),
      if (full != null) ...[
        Padding(
          padding: const EdgeInsets.only(top: Space.small),
          child: Text(full.step ?? '', key: const Key('installation-step-words')),
        ),
        Padding(
          padding: const EdgeInsets.only(top: Space.tight),
          child: Text(switch (machine.kind) {
            'wsl' => 'Type it in a terminal inside the distribution ${machine.distribution}:',
            _ when machine.isThisComputer => 'Type it in a terminal on this computer:',
            _ => 'Type it in a terminal on ${machine.name}:',
          }),
        ),
        _Command(line: full.command ?? '', id: 'installation-step-command'),
        // Where the window reaches the entry itself, it takes the step too; a WSL distribution's login is read from
        // the distribution when its plan is asked.
        if (offersTheStep(machine))
          _stepButton(context, FullInstallation(login), enabled: login.isNotEmpty || machine.kind == 'wsl'),
        if (machine.kind == 'wsl')
          const Text(
            'The full installation is made for Ubuntu 26.04; on another system only the minimal one is offered.',
          ),
      ],
      if (step != null) ...[
        const Padding(
          padding: EdgeInsets.only(top: Space.small),
          child: Text('The step back to the minimal installation, on the console:'),
        ),
        _Command(line: consoleCommand(machine, step), id: 'installation-step-command'),
        _stepButton(context, step, enabled: true),
      ],
      const SizedBox(height: Space.small),
    ];
  }

  /// The button that takes [step] through the entry, where a change may be asked; nothing where none may.
  Widget _stepButton(BuildContext context, InstallationAction step, {required bool enabled}) => onAct == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: Space.tight),
          child: Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              key: const Key('installation-step'),
              onPressed: _canAct && enabled ? () => _act(context, step) : null,
              child: Text(actionTitle(step)),
            ),
          ),
        );
}

String _stateWords(Feature feature) => switch (feature.state) {
  FeatureState.installed => 'installed',
  FeatureState.absent => 'absent',
  FeatureState.installing => 'being installed now',
  FeatureState.removing => 'being taken out now',
  FeatureState.partial => switch (feature.stopped) {
    'removing' => 'partial: its removal stopped halfway',
    'installing' => 'partial: its install stopped halfway',
    _ => 'partial: its package is not wholly installed',
  },
  FeatureState.unread => 'could not read',
};

/// One feature: how it stands, who holds it, and the console line that changes it.
class _FeatureRow extends StatelessWidget {
  const _FeatureRow({
    required this.machine,
    required this.kind,
    required this.feature,
    required this.changing,
    required this.onAct,
  });

  final Machine machine;
  final InstallationKind kind;
  final Feature feature;
  final void Function(InstallationAction action)? onAct;

  /// Whether a run changes the installation now, when this feature offers no change of its own.
  final bool changing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (icon, colour, tone) = switch (feature.state) {
      FeatureState.installed => (Icons.check_circle_outline, scheme.primary, 'ok'),
      FeatureState.absent => (Icons.remove_circle_outline, scheme.outline, 'absent'),
      FeatureState.installing || FeatureState.removing => (Icons.sync, scheme.tertiary, 'waiting'),
      FeatureState.partial => (Icons.warning_amber_outlined, scheme.error, 'degraded'),
      FeatureState.unread => (Icons.help_outline, scheme.error, 'not answering'),
    };
    // A minimal installation changes no feature: the step to the full one comes first.
    final action = kind == InstallationKind.minimal || changing
        ? null
        : switch (feature.state) {
            FeatureState.installed => RemoveFeature(feature.name),
            FeatureState.absent => InstallFeature(feature.name),
            FeatureState.partial =>
              feature.stopped == 'removing' ? RemoveFeature(feature.name) : InstallFeature(feature.name),
            FeatureState.installing || FeatureState.removing || FeatureState.unread => null,
          };
    return LeafListRow(
      key: ValueKey<String>('feature ${feature.name}'),
      leading: Icon(icon, size: Sizes.mark, color: colour),
      title: featureTitle(feature.name),
      titleKey: const Key('feature'),
      state: _stateWords(feature),
      toneWords: tone,
      subtitleMaxLines: null,
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (feature.state == FeatureState.unread && feature.reason != null)
            Text(feature.reason!, key: const Key('feature-unread-reason')),
          if (feature.holders.isNotEmpty) ...[
            Text(
              feature.holders.length == 1 ? 'Held by:' : 'Held by ${feature.holders.length}:',
              key: const Key('feature-holders'),
            ),
            for (final holder in feature.holders) Text(holder.words),
          ],
          if (action != null) _Command(line: consoleCommand(machine, action), id: 'feature-command ${feature.name}'),
        ],
      ),
      trailing: action == null
          ? null
          : TextButton(
              key: ValueKey<String>('feature-act ${feature.name}'),
              onPressed: onAct == null ? null : () => onAct!(action),
              child: Text(action is RemoveFeature ? 'Take out' : 'Install'),
            ),
    );
  }
}

/// A console line, selectable and whole.
class _Command extends StatelessWidget {
  const _Command({required this.line, required this.id});

  final String line;
  final String id;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Space.tight),
    child: SelectableText(
      line,
      key: ValueKey<String>(id),
      style: const TextStyle(fontFamily: 'monospace'),
    ),
  );
}

/// One run of the entry: its plan and the yes before anything runs, then its steps live, and how it ended.
class _RunPanel extends StatefulWidget {
  const _RunPanel({
    required this.run,
    required this.machine,
    required this.onGo,
    required this.onRestartDistribution,
    super.key,
  });

  final InstallationRun run;
  final Machine machine;
  final void Function(String? password)? onGo;
  final VoidCallback? onRestartDistribution;

  @override
  State<_RunPanel> createState() => _RunPanelState();
}

class _RunPanelState extends State<_RunPanel> {
  // The password lives in this field alone, and only until it is handed to the run.
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final run = widget.run;
    final action = run.action;
    final theme = Theme.of(context);
    final title = action == null ? 'A change of this machine\'s installation' : actionTitle(action);
    return Card(
      margin: const EdgeInsets.only(bottom: Space.normal),
      child: Padding(
        padding: const EdgeInsets.all(Space.normal),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(title, key: const Key('installation-run-title'), style: theme.textTheme.titleSmall),
            const SizedBox(height: Space.tight),
            ..._body(context, run, action),
          ],
        ),
      ),
    );
  }

  List<Widget> _body(BuildContext context, InstallationRun run, InstallationAction? action) => <Widget>[
    ..._outcome(context, run, action),
    // What the run said beside its steps, with its result whatever it was.
    if (run.phase != InstallationRunPhase.idle)
      for (final (index, note) in run.notes.indexed) Text(note, key: Key('installation-run-note-$index')),
  ];

  List<Widget> _outcome(BuildContext context, InstallationRun run, InstallationAction? action) {
    final error = TextStyle(color: Theme.of(context).colorScheme.error);
    switch (run.phase) {
      case InstallationRunPhase.idle:
        return const [];
      case InstallationRunPhase.planning:
        return const [Text('Reading what it would do. Nothing runs yet.', key: Key('installation-run-planning'))];
      case InstallationRunPhase.planned:
        final total = run.planned.fold<int>(0, (sum, step) => sum + (step.seconds ?? 0));
        return <Widget>[
          Text(
            run.planned.isEmpty ? 'It names no step.' : 'It takes these steps, about ${_minutes(total)}:',
            key: const Key('installation-run-plan'),
          ),
          for (final step in run.planned)
            Text('• ${step.text}${step.seconds == null ? '' : ' (${_minutes(step.seconds!)})'}'),
          if (action is RemoveFeature)
            Padding(
              padding: const EdgeInsets.only(top: Space.tight),
              child: Text(
                'What goes with it: ${featureTitle(action.feature)} and all it keeps on this machine. A program that '
                'holds it stops the removal, and then nothing is removed.',
                key: const Key('installation-run-goes'),
              ),
            ),
          if (action is MinimalInstallation)
            const Padding(
              padding: EdgeInsets.only(top: Space.tight),
              child: Text(
                'What goes with it: every feature, your login\'s place in the group, and what the full installation '
                'added. A program that holds a feature stops it, and then nothing is removed.',
                key: Key('installation-run-goes'),
              ),
            ),
          const SizedBox(height: Space.small),
          if (widget.machine.kind == 'wsl')
            const Text('It runs as root in the distribution.')
          else if (!widget.machine.needsATunnel)
            const Text('Your computer asks for the administrator password once.')
          else
            TextField(
              key: const Key('installation-password'),
              controller: _password,
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              decoration: InputDecoration(labelText: 'The administrator password of ${widget.machine.name}'),
            ),
          const SizedBox(height: Space.small),
          Wrap(
            spacing: Space.small,
            children: <Widget>[
              FilledButton(
                key: const Key('installation-go'),
                onPressed: widget.onGo == null
                    ? null
                    : () {
                        final given = widget.machine.needsATunnel && widget.machine.kind != 'wsl'
                            ? _password.text
                            : null;
                        _password.clear();
                        widget.onGo!(given);
                      },
                child: const Text('Do it'),
              ),
              // Nothing ran: the plan is left, and another change may be asked.
              TextButton(
                key: const Key('installation-not-now'),
                onPressed: () {
                  _password.clear();
                  run.drop();
                },
                child: const Text('Not now'),
              ),
            ],
          ),
        ];
      case InstallationRunPhase.running:
        return <Widget>[
          Text(
            run.run == null ? 'Starting it.' : 'Running. It goes on if this window closes, and is followed again.',
            key: const Key('installation-run-running'),
          ),
          ..._steps(run),
        ];
      case InstallationRunPhase.done:
        return <Widget>[
          const Text('Done.', key: Key('installation-run-done')),
          ..._steps(run),
          if (action is FullInstallation || action is MinimalInstallation) ...[
            Text(
              widget.machine.kind == 'wsl'
                  ? 'It takes effect at the next start of the distribution.'
                  : 'It takes effect when you log in again.',
              key: const Key('installation-run-log-in-again'),
            ),
            if (widget.machine.kind == 'wsl' && widget.onRestartDistribution != null)
              Padding(
                padding: const EdgeInsets.only(top: Space.tight),
                child: OutlinedButton(
                  key: const Key('installation-restart-distribution'),
                  onPressed: widget.onRestartDistribution,
                  child: const Text('Restart the distribution…'),
                ),
              ),
          ],
        ];
      case InstallationRunPhase.held:
        return <Widget>[
          Text('Nothing was removed: it is held.', key: const Key('installation-run-held'), style: error),
          for (final line in run.held) ...[
            Text('${featureTitle(line.feature)} is held by:'),
            for (final holder in line.holders) Text('• ${holder.words}'),
          ],
          const Text('Take it out once these have ended.'),
        ];
      case InstallationRunPhase.failed:
      case InstallationRunPhase.unchecked:
      case InstallationRunPhase.refused:
      case InstallationRunPhase.broken:
        return <Widget>[
          Text(run.problem ?? 'It did not end done.', key: const Key('installation-run-problem'), style: error),
          ..._steps(run),
        ];
    }
  }

  List<Widget> _steps(InstallationRun run) => <Widget>[
    for (final step in run.steps)
      if (step.text != null)
        Text(
          '${switch (step.state) {
            'started' => '…',
            'failed' => '✗',
            _ => '✓',
          }} ${step.text}',
          key: ValueKey<String>('installation-step ${step.task}'),
        ),
  ];

  static String _minutes(int seconds) => seconds < 90 ? '$seconds seconds' : '${(seconds / 60).round()} minutes';
}
