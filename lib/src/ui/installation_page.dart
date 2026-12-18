import 'dart:async';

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

  /// The machine's login, for the console line of an install, where the window knows it without asking the machine:
  /// this computer's own; null for any other.
  final String? person;

  /// The run of the machine's installation entry, where one was asked or is going.
  final InstallationRun? run;

  /// Asks the plan of an action, which shows before anything runs; null where nothing here runs the machine's entry.
  final void Function(InstallationAction action)? onAct;

  /// Starts the planned action, with the administrator's password where the machine's way in needs it.
  final void Function(String? password)? onGo;

  /// Restarts a WSL distribution after a run that touched its set-up, after its own question.
  final VoidCallback? onRestartDistribution;

  /// Whether a change may be asked now: nothing is going on, and the machine's entry is reached from here.
  bool get _canAct =>
      onAct != null &&
      !(run?.busy ?? false) &&
      run?.phase != InstallationRunPhase.asking &&
      run?.phase != InstallationRunPhase.planned;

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
        ],
        emptyWords: 'Porelo named no feature.',
        rows: <FilteredRow>[
          for (final feature in features)
            (
              words: '${featureTitle(feature.name)} ${feature.name} ${_stateWords(feature)}',
              child: _FeatureRow(
                machine: machine,
                kind: said!.kind,
                person: plainLogin(run?.person ?? person),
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
}

String _stateWords(Feature feature) => switch (feature.state) {
  FeatureState.installed => feature.before ? 'already on this machine' : 'installed',
  FeatureState.absent => 'absent',
  FeatureState.installing => 'being installed now',
  FeatureState.removing => 'being taken out now',
  FeatureState.partial => switch (feature.stopped) {
    'removing' => 'partial: its removal stopped halfway',
    'installing' => 'partial: its install stopped halfway',
    _ when feature.missing.isEmpty => 'partial: what is missing was not said',
    _ => 'partial: missing ${feature.missing.join(', ')}',
  },
  FeatureState.unread => 'could not read',
};

/// One feature: how it stands, who holds it, and the console line that changes it.
class _FeatureRow extends StatelessWidget {
  const _FeatureRow({
    required this.machine,
    required this.kind,
    required this.person,
    required this.feature,
    required this.changing,
    required this.onAct,
  });

  final Machine machine;
  final InstallationKind kind;

  /// The machine's own login, which an install names but on a host; null while it is not known.
  final String? person;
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
    final action = changing
        ? null
        : switch (feature.state) {
            // What stood there before Porelo is not Porelo's to take out.
            FeatureState.installed => feature.before ? null : RemoveFeature(feature.name),
            FeatureState.absent => InstallFeature(feature.name),
            FeatureState.partial =>
              feature.stopped == 'removing' ? RemoveFeature(feature.name) : InstallFeature(feature.name),
            FeatureState.installing || FeatureState.removing || FeatureState.unread => null,
          };
    // A line that would be refused is left out: an install names the machine's login, but on a host.
    final typed = switch (action) {
      InstallFeature() when kind != InstallationKind.host =>
        person == null ? null : InstallFeature(feature.name, person: person),
      _ => action,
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
          if (typed != null) _Command(line: consoleCommand(machine, typed), id: 'feature-command ${feature.name}'),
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

/// The question whether the set-up no feature needs any more goes with the last one: yes, no, or null where it was left.
class _SetupQuestion extends StatelessWidget {
  const _SetupQuestion({required this.machine, required this.unneeded});

  final Machine machine;
  final UnneededLine unneeded;

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const Key('setup-question'),
    scrollable: true,
    title: const Text('Take out the set-up too?'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (unneeded.msg.trim().isNotEmpty) Text(unneeded.msg),
        if (unneeded.packages.isNotEmpty)
          Text('Packages: ${unneeded.packages.join(', ')}', key: const Key('setup-question-packages')),
        if (unneeded.groups.isNotEmpty) Text('Groups: ${unneeded.groups.join(', ')}'),
        if (unneeded.people.isNotEmpty) Text('Logins taken out of them: ${unneeded.people.join(', ')}'),
        const SizedBox(height: Space.small),
        Text(
          'The window does not ask again once it is kept. It can be taken out later by hand, in a terminal '
          '${machine.kind == 'wsl'
              ? 'on Windows'
              : machine.needsATunnel
              ? 'on ${machine.name}'
              : 'on this computer'}:',
        ),
        _Command(line: setupRemovalCommand(machine), id: 'setup-question-command'),
      ],
    ),
    actions: <Widget>[
      TextButton(
        key: const Key('setup-question-leave'),
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Not now'),
      ),
      TextButton(
        key: const Key('setup-question-keep'),
        onPressed: () => Navigator.of(context).pop(false),
        child: const Text('Keep the set-up'),
      ),
      TextButton(
        key: const Key('setup-question-take-out'),
        onPressed: () => Navigator.of(context).pop(true),
        child: const Text('Take it out too'),
      ),
    ],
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

  /// Whether the question about the set-up is open, so a rebuild opens no second one.
  bool _questionOpen = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  /// Asks whether the set-up nothing needs any more goes too. Closing the question leaves everything as it is.
  Future<void> _ask() async {
    final run = widget.run;
    final unneeded = run.unneeded;
    if (!mounted || unneeded == null || run.phase != InstallationRunPhase.asking) {
      _questionOpen = false;
      return;
    }
    final tooGoes = await showDialog<bool>(
      context: context,
      builder: (context) => _SetupQuestion(machine: widget.machine, unneeded: unneeded),
    );
    _questionOpen = false;
    // A page left meanwhile asks again once it is shown.
    if (!mounted || run.phase != InstallationRunPhase.asking) return;
    if (tooGoes == null) return run.drop();
    await run.answer(setupToo: tooGoes);
  }

  /// The title of [action], with the features its plan installs beside the one asked.
  static String _title(InstallationRun run, InstallationAction action) {
    final parts = {for (final step in run.planned) step.part};
    final beside = [
      if (action is InstallFeature)
        for (final name in featureOrder)
          if (name != action.feature && parts.contains(name)) featureTitle(name),
    ];
    return beside.isEmpty ? actionTitle(action) : '${actionTitle(action)}, with ${beside.join(' and ')}';
  }

  @override
  Widget build(BuildContext context) {
    final run = widget.run;
    if (run.phase == InstallationRunPhase.asking && !_questionOpen) {
      _questionOpen = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_ask()));
    }
    final action = run.action;
    final theme = Theme.of(context);
    final title = action == null ? 'A change of this machine\'s installation' : _title(run, action);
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
      case InstallationRunPhase.asking:
        return const [
          Text('Waiting for your answer whether the set-up goes too.', key: Key('installation-run-asking')),
        ];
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
                'What goes with it: ${featureTitle(action.feature)} and all it keeps on this machine'
                '${action.withSetup ? ', and the set-up nothing needs any more' : ''}. A program that '
                'holds it stops the removal, and then nothing is removed.',
                key: const Key('installation-run-goes'),
              ),
            ),
          if (action is InstallFeature &&
              action.person != null &&
              run.touchesSetup &&
              widget.machine.needsATunnel &&
              widget.machine.kind != 'wsl')
            const Padding(
              padding: EdgeInsets.only(top: Space.tight),
              child: Text(
                'This machine becomes a computer of your own. One meant as a host for several people is set up as a '
                'server instead, under Add a machine.',
                key: Key('installation-run-own-computer'),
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
          if (run.touchesSetup) ...[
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
