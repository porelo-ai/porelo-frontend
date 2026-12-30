import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../app/feature_words.dart';
import '../app/installation.dart';
import '../app/installation_commands.dart';
import '../app/installation_run.dart';
import '../app/machines.dart';
import '../app/step_times.dart';
import 'dialog_scroll.dart';
import 'expandable_list_row.dart';
import 'filtered_list_section.dart';
import 'setup_parts.dart';
import 'tokens.dart';

/// What one machine carries of Porelo, with explanations and a plan dialog before each change.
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

  /// Whether a change may be asked now: nothing is going on, or may still go on, and the machine's entry is reached
  /// from here.
  bool get _canAct =>
      onAct != null &&
      !(run?.busy ?? false) &&
      !(run?.mayGoOn ?? false) &&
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
    // While it is read anew, or still to be read after a run, what was known before stays, said to be of before.
    final said = installation.said ?? installation.last;
    final before = installation.said == null && said != null;
    final features = said == null
        ? const <Feature>[]
        : [
            for (final name in featureOrder)
              said.features.where((each) => each.name == name).firstOrNull ??
                  Feature(name: name, state: FeatureState.unread, reason: 'Porelo did not name it.'),
          ];
    final ends = RowEnds(
      states: [for (final feature in features) _stateWords(feature)],
      actions: const [
        TextButton(onPressed: null, child: Text(_install)),
        TextButton(onPressed: null, child: Text(_takeOut)),
      ],
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.all(Space.normal),
      child: FilteredListSection(
        key: ValueKey<String>('list ${head.id}'),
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
        staleRows: head.stale || before,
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
              kind: said?.kind,
              person: plainLogin(run?.person ?? person),
              onGo: onGo,
              onReadAgain: installation.busy ? null : onReadAgain,
              onRestartDistribution: onRestartDistribution,
            ),
          if (before)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.small),
              child: Text(
                installation.busy
                    ? 'These features are as read before. They are being read again.'
                    : 'These features are as read before the change. They are read again once ${machine.name} answers.',
                key: const Key('installation-from-before'),
              ),
            ),
        ],
        emptyWords: 'Porelo named no feature.',
        rows: <FilteredRow>[
          for (final feature in features)
            (
              words:
                  '${featureTitle(feature.name)} ${feature.name} ${featureWords[feature.name]?.line ?? ''} '
                  '${_stateWords(feature)} ${_partialWords(feature) ?? ''}',
              child: _FeatureRow(
                machine: machine,
                feature: feature,
                ends: ends,
                // Nothing is offered on what may no longer be so.
                changing: before || _changing(features),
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

const _install = 'Install';
const _takeOut = 'Take out';

String _stateWords(Feature feature) => switch (feature.state) {
  FeatureState.installed => feature.before ? 'already on this machine' : 'installed',
  FeatureState.absent => 'not installed',
  FeatureState.installing => 'being installed now',
  FeatureState.removing => 'being taken out now',
  FeatureState.partial => 'partial',
  FeatureState.unread => 'could not read',
};

/// Why [feature] is partial, for the row's own lines, where it is read whole; null for any other state.
String? _partialWords(Feature feature) => feature.state != FeatureState.partial
    ? null
    : switch (feature.stopped) {
        'removing' => 'Its removal stopped halfway.',
        'installing' => 'Its install stopped halfway.',
        _ when feature.missing.isEmpty => 'What is missing was not said.',
        _ => 'Missing: ${feature.missing.join(', ')}',
      };

/// One feature: what it is for, how it stands and who uses it.
class _FeatureRow extends StatelessWidget {
  const _FeatureRow({
    required this.machine,
    required this.feature,
    required this.ends,
    required this.changing,
    required this.onAct,
  });

  final Machine machine;
  final Feature feature;

  /// What all the features' rows end in.
  final RowEnds ends;
  final void Function(InstallationAction action)? onAct;

  /// Whether a run changes the installation now, when this feature offers no change of its own.
  final bool changing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final words = featureWords[feature.name];
    final (icon, colour, tone) = switch (feature.state) {
      FeatureState.installed => (Icons.check_circle_outline, scheme.primary, 'ok'),
      FeatureState.absent => (Icons.remove_circle_outline, scheme.outline, 'absent'),
      FeatureState.installing || FeatureState.removing => (Icons.sync, scheme.tertiary, 'waiting'),
      FeatureState.partial => (Icons.warning_amber_outlined, scheme.error, 'degraded'),
      FeatureState.unread => (Icons.help_outline, scheme.error, 'not answering'),
    };
    final cannot = words?.cannotWorkOn(machine.kind) ?? false;
    final action = changing
        ? null
        : switch (feature.state) {
            // What stood there before Porelo is not Porelo's to take out.
            FeatureState.installed => feature.before ? null : RemoveFeature(feature.name),
            FeatureState.absent => cannot ? null : InstallFeature(feature.name),
            FeatureState.partial =>
              feature.stopped == 'removing' || cannot ? RemoveFeature(feature.name) : InstallFeature(feature.name),
            FeatureState.installing || FeatureState.removing || FeatureState.unread => null,
          };
    return LeafListRow(
      key: ValueKey<String>('feature ${feature.name}'),
      leading: Icon(icon, size: Sizes.mark, color: colour),
      title: featureTitle(feature.name),
      titleKey: const Key('feature'),
      titleBeside: words == null
          ? null
          : IconButton(
              key: ValueKey<String>('feature-info ${feature.name}'),
              tooltip: 'About ${featureTitle(feature.name)}',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.info_outline, size: Sizes.pageInfo),
              onPressed: () => unawaited(
                showDialog<void>(
                  context: context,
                  builder: (context) => _FeatureExplanation(feature: feature.name, words: words, kind: machine.kind),
                ),
              ),
            ),
      state: _stateWords(feature),
      ends: ends,
      toneWords: tone,
      subtitleMaxLines: null,
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (words != null) Text(cannot ? 'Does not work in a VM on a Mac.' : words.line),
          if (feature.state == FeatureState.unread && feature.reason != null)
            Text(feature.reason!, key: const Key('feature-unread-reason')),
          if (_partialWords(feature) case final why?) Text(why, key: const Key('feature-partial-why')),
          if (feature.holders.isNotEmpty)
            Column(
              key: const Key('feature-holders'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [for (final holder in feature.holders) Text(holder.words)],
            ),
        ],
      ),
      trailing: action == null
          ? null
          : TextButton(
              key: ValueKey<String>('feature-act ${feature.name}'),
              onPressed: onAct == null ? null : () => onAct!(action),
              child: Text(action is RemoveFeature ? _takeOut : _install),
            ),
    );
  }
}

/// The feature's purpose and consequences, before the person decides to change it.
class _FeatureExplanation extends StatelessWidget {
  const _FeatureExplanation({required this.feature, required this.words, required this.kind});

  final String feature;
  final FeatureWords words;
  final String kind;

  @override
  Widget build(BuildContext context) {
    final parts = <({String title, String words})>[
      (title: 'What it is', words: words.what),
      (title: 'When you need it', words: words.needed),
      (title: 'What it needs and brings', words: words.brings),
      (title: 'When you take it out', words: words.takenOut),
      if (words.whyNotOn(kind) case final here?) (title: 'On this machine', words: here),
    ];
    return AlertDialog(
      key: ValueKey<String>('feature-explanation $feature'),
      title: Text(featureTitle(feature)),
      content: SizedBox(
        width: Sizes.dialog,
        child: DialogScroll(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Space.small,
            children: <Widget>[
              for (final part in parts)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(part.title, style: Theme.of(context).textTheme.titleSmall),
                    Text(part.words),
                  ],
                ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const Key('feature-close'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

/// The same manual alternative for installing and taking out, beside the plan's confirmation.
class _ManualCommand extends StatelessWidget {
  const _ManualCommand({required this.machine, required this.action, required this.kind, required this.person});

  final Machine machine;
  final InstallationAction? action;
  final InstallationKind? kind;
  final String? person;

  @override
  Widget build(BuildContext context) {
    final command = featureCommand(machine, action, kind: kind, person: person);
    return Folded(
      what: 'the command',
      foldKey: const Key('installation-show-command'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.small,
        children: <Widget>[
          if (command.line case final line?) ...[
            Text(
              'To do it yourself, copy this line and run it as root in a terminal '
              '${machine.kind == 'wsl'
                  ? 'on Windows'
                  : machine.isLima
                  ? 'inside the Lima VM'
                  : machine.isThisComputer
                  ? 'on this computer'
                  : 'on ${machine.name}'}.',
            ),
            CopiedLines(
              line,
              linesKey: const Key('installation-command'),
              copyKey: const Key('installation-copy-command'),
            ),
          ] else
            Text(command.missing!, key: const Key('installation-command-missing')),
        ],
      ),
    );
  }
}

/// A console line, selectable and whole.
class _Command extends StatelessWidget {
  const _Command({required this.line, required this.id});

  final String line;
  final Key id;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Space.tight),
    child: SelectableText(
      line,
      key: id,
      style: const TextStyle(fontFamily: 'monospace'),
    ),
  );
}

/// Whether the set-up no feature needs goes with the last one: yes, no, or null where the question was left.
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
        _Command(line: setupRemovalCommand(machine), id: const Key('setup-question-command')),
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
    required this.kind,
    required this.person,
    required this.onGo,
    required this.onReadAgain,
    required this.onRestartDistribution,
    super.key,
  });

  final InstallationRun run;
  final Machine machine;
  final InstallationKind? kind;
  final String? person;
  final void Function(String? password)? onGo;

  /// Reads the installation again, and follows a run lost sight of; null while it is being read.
  final VoidCallback? onReadAgain;
  final VoidCallback? onRestartDistribution;

  @override
  State<_RunPanel> createState() => _RunPanelState();
}

class _RunPanelState extends State<_RunPanel> {
  /// The steps opened to their parts, by task.
  final _opened = <String>{};

  /// Moves the running step's time, only while one runs.
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _tick();
  }

  @override
  void didUpdateWidget(_RunPanel old) {
    super.didUpdateWidget(old);
    _tick();
  }

  void _tick() {
    if (widget.run.runningStep == null) {
      _ticker?.cancel();
      _ticker = null;
      return;
    }
    _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  /// Whether the question about the set-up is open, so a rebuild opens no second one.
  bool _questionOpen = false;

  bool _planOpen = false;

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  /// Leaves a run that may still go on, once the person read that it may.
  Future<void> _leave() async {
    final run = widget.run;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('leave-run-question'),
        title: const Text('Leave this run?'),
        content: Text(
          'The run may still go on: this window no longer shows how it ends, and another change could meet it on '
          '${widget.machine.name}.',
        ),
        actions: <Widget>[
          TextButton(
            key: const Key('leave-run-keep'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep it'),
          ),
          TextButton(
            key: const Key('leave-run-leave'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Leave this run'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (sure ?? false) run.leave();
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
    if (!mounted) return;
    _questionOpen = false;
    // A page left meanwhile asks again once it is shown.
    if (run.phase != InstallationRunPhase.asking) return;
    if (tooGoes == null) return run.drop();
    await run.answer(setupToo: tooGoes);
    if (!mounted) return;
  }

  Future<void> _confirm() async {
    final run = widget.run;
    if (!mounted || run.phase != InstallationRunPhase.planned) {
      _planOpen = false;
      return;
    }
    final goes = await showDialog<bool>(
      context: context,
      builder: (context) =>
          _PlanDialog(run: run, machine: widget.machine, kind: widget.kind, person: widget.person, onGo: widget.onGo),
    );
    if (!mounted) return;
    _planOpen = false;
    // Dismissing a plan is never consent to run it.
    if (!(goes ?? false) && run.phase == InstallationRunPhase.planned) run.drop();
  }

  @override
  Widget build(BuildContext context) {
    final run = widget.run;
    if (run.phase == InstallationRunPhase.asking && !_questionOpen) {
      _questionOpen = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_ask()));
    }
    if (run.phase == InstallationRunPhase.planned) {
      if (!_planOpen) {
        _planOpen = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_confirm()));
      }
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final title = run.title ?? 'A change of this machine\'s installation';
    return Card(
      margin: const EdgeInsets.only(bottom: Space.normal),
      child: Padding(
        padding: const EdgeInsets.all(Space.normal),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(title, key: const Key('installation-run-title'), style: theme.textTheme.titleSmall),
            const SizedBox(height: Space.tight),
            ..._body(context, run),
          ],
        ),
      ),
    );
  }

  List<Widget> _body(BuildContext context, InstallationRun run) => <Widget>[
    ..._outcome(context, run),
    // What the run said beside its steps, with its result whatever it was.
    if (run.phase != InstallationRunPhase.idle)
      for (final (index, note) in run.notes.indexed) Text(note, key: Key('installation-run-note $index')),
  ];

  List<Widget> _outcome(BuildContext context, InstallationRun run) {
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
        return const [];
      case InstallationRunPhase.running:
        return <Widget>[
          if (run.timeLeft case final left?) Text(left, key: const Key('installation-run-left')),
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
          if (run.mayGoOn) ...[
            const Text(
              'No other change is offered until its end is read or it is left.',
              key: Key('installation-run-holds'),
            ),
            const SizedBox(height: Space.small),
            Wrap(
              spacing: Space.small,
              children: <Widget>[
                FilledButton(
                  key: const Key('installation-run-read-again'),
                  onPressed: widget.onReadAgain,
                  child: const Text('Read again'),
                ),
                TextButton(
                  key: const Key('installation-run-leave'),
                  onPressed: () => unawaited(_leave()),
                  child: const Text('Leave this run'),
                ),
              ],
            ),
          ],
          ..._steps(run),
        ];
    }
  }

  List<Widget> _steps(InstallationRun run) => <Widget>[
    const SizedBox(height: Space.tight),
    for (final step in run.steps)
      _StepRow(
        key: ValueKey<String>('installation-step ${step.planned.task}'),
        step: step,
        words: _words(run, step),
        open: _opened.contains(step.planned.task),
        onOpen: step.parts.isEmpty
            ? null
            : () => setState(() {
                if (!_opened.remove(step.planned.task)) _opened.add(step.planned.task);
              }),
      ),
    const SizedBox(height: Space.tight),
  ];

  /// Where [step] stands, in words; a step the run never said anything of is never said to be done.
  static String _words(InstallationRun run, RunStep step) {
    final usual = step.planned.seconds;
    switch (step.state) {
      case RunStepState.toCome:
        final about = usual == null ? '' : ', about ${shortTime(usual)}';
        return switch (run.phase) {
          InstallationRunPhase.planned => usual == null ? '' : 'about ${shortTime(usual)}',
          InstallationRunPhase.running => 'to come$about',
          InstallationRunPhase.done || InstallationRunPhase.broken => 'not known whether it ran',
          _ => 'did not run',
        };
      case RunStepState.running:
        final running = run.secondsRunning(step);
        return overrunWords(running: running, usual: usual) ??
            (running == null ? 'running' : 'running for ${shortTime(running)}');
      case RunStepState.done:
        return step.took == null ? 'done' : 'done, took ${shortTime(step.took!)}';
      case RunStepState.skipped:
        return 'skipped, nothing to do';
      case RunStepState.failed:
        return 'failed';
      case RunStepState.unfinished:
        return 'not known how it ended';
    }
  }
}

/// Owns the confirmation fields until the dialog's closing transition has finished.
class _PlanDialog extends StatefulWidget {
  const _PlanDialog({
    required this.run,
    required this.machine,
    required this.kind,
    required this.person,
    required this.onGo,
  });

  final InstallationRun run;
  final Machine machine;
  final InstallationKind? kind;
  final String? person;
  final void Function(String? password)? onGo;

  @override
  State<_PlanDialog> createState() => _PlanDialogState();
}

class _PlanDialogState extends State<_PlanDialog> {
  // The field lives as long as its route, including the closing transition.
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const Key('installation-plan-dialog'),
    title: Text(widget.run.title ?? 'Change this machine\'s installation'),
    content: SizedBox(
      width: Sizes.dialog,
      child: DialogScroll(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: _plan(context),
        ),
      ),
    ),
    actions: <Widget>[
      // Nothing ran: the plan is left, and another change may be asked.
      TextButton(
        key: const Key('installation-not-now'),
        onPressed: () => Navigator.of(context).pop(false),
        child: const Text('Not now'),
      ),
      FilledButton(
        key: const Key('installation-go'),
        onPressed: widget.onGo == null ? null : _go,
        child: Text(widget.run.action is InstallFeature ? _install : _takeOut),
      ),
    ],
  );

  void _go() {
    final given =
        widget.machine.needsATunnel &&
            widget.machine.kind != 'wsl' &&
            !widget.machine.isLima &&
            !widget.machine.rootLoginIsRoot
        ? _password.text
        : null;
    _password.clear();
    Navigator.of(context).pop(true);
    widget.onGo!(given);
  }

  List<Widget> _plan(BuildContext context) {
    final run = widget.run;
    final action = run.action;
    final total = run.planned.fold<int>(0, (sum, step) => sum + (step.seconds ?? 0));
    return <Widget>[
      Text(
        run.planned.isEmpty ? 'It names no step.' : 'It takes these steps, about ${shortTime(total)}:',
        key: const Key('installation-run-plan'),
      ),
      const SizedBox(height: Space.tight),
      for (final step in run.steps)
        _StepRow(
          key: ValueKey<String>('installation-step ${step.planned.task}'),
          step: step,
          words: _RunPanelState._words(run, step),
          open: false,
          onOpen: null,
        ),
      const SizedBox(height: Space.tight),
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
          widget.machine.kind != 'wsl' &&
          !widget.machine.isLima)
        const Padding(
          padding: EdgeInsets.only(top: Space.tight),
          child: Text(
            'This machine becomes a computer of your own. One meant as a host for several people is set up as a '
            'server instead, under Add a machine.',
            key: Key('installation-run-own-computer'),
          ),
        ),
      const SizedBox(height: Space.small),
      _ManualCommand(
        machine: widget.machine,
        action: action,
        kind: widget.kind,
        person: plainLogin(run.person ?? widget.person),
      ),
      const SizedBox(height: Space.small),
      if (widget.machine.kind == 'wsl')
        const Text('It runs as root in the distribution.')
      else if (widget.machine.isLima)
        const Text('It runs as root in the VM.')
      else if (!widget.machine.needsATunnel)
        const Text('Your computer asks for the administrator password once.')
      else if (widget.machine.rootLoginIsRoot)
        Text('It runs as ${widget.machine.rootLogin}.')
      else
        TextField(
          key: const Key('installation-password'),
          controller: _password,
          obscureText: true,
          enableSuggestions: false,
          autocorrect: false,
          decoration: InputDecoration(labelText: 'The administrator password of ${widget.machine.name}'),
        ),
      for (final (index, note) in run.notes.indexed) Text(note, key: Key('installation-run-note $index')),
    ];
  }
}

/// One step of a run: its mark, its words and where it stands; a click opens it to its inner tasks and output.
class _StepRow extends StatelessWidget {
  const _StepRow({required this.step, required this.words, required this.open, required this.onOpen, super.key});

  final RunStep step;
  final String words;
  final bool open;

  /// Opens or closes it; null while it has nothing to show.
  final VoidCallback? onOpen;

  static (IconData, Color) _mark(RunStepState state, ColorScheme scheme) => switch (state) {
    RunStepState.toCome => (Icons.radio_button_unchecked, scheme.outline),
    RunStepState.running => (Icons.sync, scheme.tertiary),
    RunStepState.done => (Icons.check_circle_outline, scheme.primary),
    RunStepState.skipped => (Icons.remove_circle_outline, scheme.outline),
    RunStepState.failed => (Icons.error_outline, scheme.error),
    RunStepState.unfinished => (Icons.help_outline, scheme.error),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (icon, colour) = _mark(step.state, theme.colorScheme);
    final small = theme.textTheme.bodySmall;
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.tight),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, size: Sizes.mark, color: colour),
          const SizedBox(width: Space.small),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(step.planned.text),
                if (words.isNotEmpty) Text(words, style: small),
              ],
            ),
          ),
          if (onOpen != null) Icon(open ? Icons.expand_less : Icons.expand_more, size: Sizes.mark),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (onOpen == null)
          row
        else
          Semantics(
            button: true,
            expanded: open,
            child: InkWell(
              key: ValueKey<String>('installation-step-open ${step.planned.task}'),
              onTap: onOpen,
              child: row,
            ),
          ),
        if (open && onOpen != null)
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: Sizes.runParts),
            // The newest stands at the bottom, in sight, and only what is in sight is built.
            child: ListView.builder(
              key: ValueKey<String>('installation-step-parts ${step.planned.task}'),
              shrinkWrap: true,
              reverse: true,
              padding: const EdgeInsets.only(left: Space.wide, bottom: Space.small),
              itemCount: step.parts.length,
              itemBuilder: (context, index) {
                final part = step.parts[step.parts.length - 1 - index];
                final (icon, colour) = _mark(part.state, theme.colorScheme);
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    part.isTask
                        ? Icon(icon, size: Sizes.mark, color: colour)
                        : const SizedBox(width: Sizes.mark, height: Sizes.mark),
                    const SizedBox(width: Space.small),
                    Expanded(child: Text(part.text, style: small)),
                  ],
                );
              },
            ),
          ),
      ],
    );
  }
}
