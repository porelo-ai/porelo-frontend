import 'dart:async';

import 'package:flutter/material.dart';

import '../app/package_install.dart';
import '../app/session.dart' show copyToClipboard;
import 'dialog_scroll.dart';
import 'setup_parts.dart';
import 'tokens.dart';

/// Chooses one of the agents a machine does not have yet and installs it there.
class AgentInstallDialog extends StatefulWidget {
  /// Constructor taking the installation, which the caller lets go of once it is over.
  const AgentInstallDialog({required this.install, super.key});

  /// The installation.
  final PackageInstall install;

  @override
  State<AgentInstallDialog> createState() => _AgentInstallDialogState();
}

class _AgentInstallDialogState extends State<AgentInstallDialog> {
  PackageInstall get _install => widget.install;

  @override
  void initState() {
    super.initState();
    if (_install.offered.isNotEmpty) unawaited(_install.look());
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _install,
    builder: (context, _) => AlertDialog(
      title: Text('Install an agent on ${_install.machine.name}'),
      content: SizedBox(
        width: Sizes.dialog,
        child: DialogScroll(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Space.small,
            children: <Widget>[
              if (_install.offered.isEmpty)
                const Text('Every agent Porelo has is installed on this machine already.')
              else
                PackageInstallSteps(
                  install: _install,
                  asks: 'A coding agent does the work Porelo starts. Choose the one to install.',
                  done: 'It is offered when you start work.',
                ),
            ],
          ),
        ),
      ),
      actions: _actions(context),
    ),
  );

  List<Widget> _actions(BuildContext context) {
    void close() => Navigator.of(context).pop();
    if (_install.offered.isEmpty || _install.step == PackageInstallStep.done) {
      return <Widget>[
        FilledButton(key: const Key('package-install-close'), onPressed: close, child: const Text('Close')),
      ];
    }
    return <Widget>[
      TextButton(
        key: const Key('package-install-close'),
        onPressed: close,
        child: Text(_install.step == PackageInstallStep.installing ? 'Close, it goes on' : 'Close'),
      ),
      if (_install.step == PackageInstallStep.notHere)
        OutlinedButton(
          key: const Key('package-install-again'),
          onPressed: () => unawaited(_install.look()),
          child: const Text('Ask again'),
        ),
      if (_install.step == PackageInstallStep.choosing)
        FilledButton(
          key: const Key('package-install-go'),
          onPressed: _install.chosen == null ? null : () => unawaited(_install.install()),
          child: const Text('Install'),
        ),
    ];
  }
}

/// What [install] has got to, for a dialog to show: the choice, the line that runs, the installation going on, or why it
/// cannot be installed from here. The buttons are the dialog's.
class PackageInstallSteps extends StatelessWidget {
  /// Constructor taking the installation, what the choice [asks] and what is said once it is [done].
  const PackageInstallSteps({required this.install, required this.asks, required this.done, super.key});

  /// The installation.
  final PackageInstall install;

  /// The sentence over the choice.
  final String asks;

  /// What follows once it is installed.
  final String done;

  PackageInstall get _install => install;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: install,
    builder: (context, _) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.small,
      children: _parts(context),
    ),
  );

  List<Widget> _parts(BuildContext context) {
    return switch (_install.step) {
      PackageInstallStep.asking => <Widget>[ShortWait('Asking ${_install.machine.name} what it is…')],
      PackageInstallStep.choosing => <Widget>[
        Text(asks),
        if (_install.offered.length > 1) _choice(),
        if (_install.problem case final words?)
          Text(
            words,
            key: const Key('package-install-problem'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (_install.said.isNotEmpty) _output(opens: true),
        if (_install.chosen != null)
          Folded(what: 'the line that will run', foldKey: const Key('package-install-show-line'), child: _line()),
      ],
      PackageInstallStep.notHere => <Widget>[
        Text(_install.why ?? '', key: const Key('package-install-why')),
        const Text('Pass the line on to who looks after the machine.'),
        if (_install.offered.length > 1) _choice(),
        if (_install.chosen != null) _line(),
      ],
      PackageInstallStep.installing => <Widget>[
        LongWork(
          title: 'Installing ${_install.chosenName}',
          nowKey: const Key('package-install-now'),
          now: _install.said.isEmpty ? null : 'The machine fetches and unpacks its package.',
        ),
        if (_install.said.isNotEmpty) _output(opens: false),
      ],
      PackageInstallStep.done => <Widget>[
        CheckLine(
          mark: CheckMark.passed,
          words: '${_install.chosenName} is installed. $done',
          wordsKey: const Key('package-install-done'),
        ),
      ],
    };
  }

  Widget _choice() => RadioGroup<String>(
    groupValue: _install.chosen,
    onChanged: _install.choose,
    child: Column(
      children: <Widget>[
        for (final agent in _install.offered)
          RadioListTile<String>(
            key: Key('package-install ${agent.package}'),
            contentPadding: EdgeInsets.zero,
            visualDensity: const VisualDensity(vertical: VisualDensity.minimumDensity),
            title: Text(agent.name),
            value: agent.package,
          ),
      ],
    ),
  );

  Widget _line() => Row(
    children: <Widget>[
      Expanded(child: ShellLines(_install.shown, key: const Key('package-install-line'))),
      IconButton(
        key: const Key('package-install-copy'),
        tooltip: 'Copy the line',
        onPressed: () => unawaited(copyToClipboard(_install.shown)),
        icon: const Icon(Icons.copy_outlined, size: Sizes.rowIcon),
      ),
    ],
  );

  Widget _output({required bool opens}) => Folded(
    what: 'what the machine said',
    foldKey: const Key('package-install-show-output'),
    opens: opens,
    child: ShellLines(_install.said.join('\n'), key: const Key('package-install-output')),
  );
}

/// That a machine has no agent, with what installs one, where [onInstall] is offered.
class NoAgentYet extends StatelessWidget {
  /// Constructor taking what opens the installation.
  const NoAgentYet({required this.onInstall, this.wordsKey, super.key});

  /// Opens the installation, or null where none is offered.
  final VoidCallback? onInstall;

  /// The words' automation target.
  final Key? wordsKey;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    spacing: Space.small,
    children: <Widget>[
      Text('No agent is installed on this machine yet. Work needs one.', key: wordsKey),
      if (onInstall case final open?)
        FilledButton(key: const Key('install-first-agent'), onPressed: open, child: const Text('Install an agent…')),
    ],
  );
}
