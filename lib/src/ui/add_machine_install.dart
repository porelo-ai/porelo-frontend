import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/first_start.dart';
import '../app/machine_install.dart';
import '../app/machines.dart' show Machine;
import '../app/session.dart' show OpenTerminal;
import 'field_column.dart';
import 'following_output.dart';
import 'setup_parts.dart';
import 'typed_terminal.dart';

/// The step *Install*: what is done, what happens now, the passphrase only the person can choose, and the checks at the
/// end. [makingNow] says how far a new VM is, [password] is the field for the password `sudo` asks for.
List<Widget> installPage(
  BuildContext context,
  MachineInstall install, {
  required String where,
  String? makingNow,
  Widget? password,
  OpenTerminal? openTerminal,
}) {
  final moment = install.moment;
  final progress = install.run?.progress;
  final small = Theme.of(context).textTheme.bodySmall;
  final ended = moment == InstallMoment.done || moment == InstallMoment.notReady;
  final checks = install.start?.checks ?? const <StartCheck>[];
  Widget lines(List<Widget> children) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: children);
  return <Widget>[
    if (moment == InstallMoment.done) Text('Porelo runs on $where.', key: const Key('install-done'), style: small),
    if (moment == InstallMoment.passphrase)
      Text(
        'One thing is left that only you can do: choose the passphrase of the vault that keeps your tokens there.',
        style: small,
      ),
    if (ended)
      lines(<Widget>[
        for (final (index, check) in checks.indexed)
          CheckLine(
            mark: check.passed == null && check.words.isEmpty ? CheckMark.toCome : CheckMark.of(passed: check.passed),
            words: checkWords(check.title, check.words, passed: check.passed),
            wordsKey: Key('install-check $index'),
          ),
      ])
    else if (install.vmIsMade || (progress?.done.isNotEmpty ?? false))
      lines(<Widget>[
        for (final (index, done) in [if (install.vmIsMade) 'The VM is made', ...?progress?.done].indexed)
          CheckLine(mark: CheckMark.passed, words: done, wordsKey: Key('install-line $index')),
      ]),
    ...switch (moment) {
      InstallMoment.makingTheVm => <Widget>[
        LongWork(title: 'Making the VM', now: _going(makingNow), nowKey: const Key('install-now')),
      ],
      InstallMoment.installing => <Widget>[
        LongWork(title: 'Setting up Porelo', now: _going(progress?.now), nowKey: const Key('install-now')),
      ],
      InstallMoment.reaching => const <Widget>[ShortWait('Reaching the account tasks run as…')],
      InstallMoment.checking => <Widget>[ShortWait('Checking $where…')],
      InstallMoment.passphrase => <Widget>[
        if ((install.start?.machine, install.way) case (final machine?, final way?))
          _Passphrase(machine: machine, way: way, onOver: () => unawaited(install.check()), openTerminal: openTerminal),
      ],
      InstallMoment.stopped when password != null => <Widget>[password],
      InstallMoment.notReady when !install.start!.hasVault => <Widget>[
        OutlinedButton(
          key: const Key('install-passphrase-again'),
          onPressed: install.askForThePassphrase,
          child: const Text('Choose the passphrase'),
        ),
      ],
      _ => const <Widget>[],
    },
    if (install.problem case final problem?)
      SelectableText(
        problem,
        key: const Key('install-problem'),
        style: moment == InstallMoment.lost ? null : TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    if (progress != null && progress.lines.isNotEmpty && !ended)
      Folded(
        what: 'the output',
        foldKey: const Key('install-show-output'),
        opens: moment == InstallMoment.stopped,
        // At its end stands what stopped it.
        child: FollowingOutput(text: progress.lines.join('\n').trim(), key: const Key('install-output')),
      ),
  ];
}

String? _going(String? now) => now == null ? null : '$now…';

/// The button of the step *Install*, or null while something runs. [onDone] takes the machine that is ready.
Widget? installButton(MachineInstall install, {required ValueChanged<Machine> onDone}) => switch (install.moment) {
  InstallMoment.lost => FilledButton(
    key: const Key('install-reconnect'),
    onPressed: () => unawaited(install.goOn()),
    child: const Text('Connect again'),
  ),
  InstallMoment.stopped => FilledButton(
    key: const Key('install-again'),
    onPressed: () => unawaited(install.goOn()),
    child: const Text('Try again'),
  ),
  InstallMoment.notReady => FilledButton(
    key: const Key('install-check-again'),
    onPressed: () => unawaited(install.check()),
    child: const Text('Check again'),
  ),
  InstallMoment.done => FilledButton(
    key: const Key('install-open'),
    onPressed: () => onDone(install.start!.machine!),
    child: const Text('Open the machine'),
  ),
  _ => null,
};

/// The terminal that asks for the passphrase, open as soon as the way to the machine stands.
class _Passphrase extends StatefulWidget {
  const _Passphrase({required this.machine, required this.way, required this.onOver, this.openTerminal});

  final Machine machine;
  final PassphraseWay way;
  final VoidCallback onOver;
  final OpenTerminal? openTerminal;

  @override
  State<_Passphrase> createState() => _PassphraseState();
}

class _PassphraseState extends State<_Passphrase> {
  List<String>? _command;
  String? _problem;
  Completer<int?>? _typed;
  // Nothing can be typed into a terminal that ended without making the vault.
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    try {
      await widget.way((command) {
        if (!mounted) return Future.value();
        setState(() => _command = command);
        return (_typed = Completer<int?>()).future;
      });
    } on Exception catch (failed) {
      if (mounted) setState(() => _problem = '$failed');
      return;
    }
    if (mounted && _problem == null) widget.onOver();
  }

  void _ended(int? code) {
    if (_typed case final typed? when !typed.isCompleted) typed.complete(code);
  }

  @override
  void dispose() {
    // The way is held for as long as the terminal is.
    _ended(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FieldColumn(
    children: <Widget>[
      _terminal(context),
      if (!_failed) const Text('What you type goes straight to the machine. This window does not keep it.'),
    ],
  );

  Widget _terminal(BuildContext context) {
    if (_problem case final problem?) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SelectableText(problem, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          OutlinedButton(
            key: const Key('install-reach-again'),
            onPressed: () {
              setState(() => _problem = null);
              unawaited(_open());
            },
            child: const Text('Try again'),
          ),
        ],
      );
    }
    final command = _command;
    if (command == null) return const ShortWait('Connecting…');
    return TypedTerminal(
      task: 'vault',
      machine: widget.machine,
      command: () => command,
      openWords: 'Open a terminal to make the vault',
      opensItself: true,
      openTerminal: widget.openTerminal,
      // What stopped it stands in the terminal, so it stays until the person goes on.
      onOver: (code) {
        if (code == 0) return _ended(code);
        setState(() => _failed = true);
      },
      onRuns: (runs) {
        if (runs) setState(() => _failed = false);
      },
      besideAgain: OutlinedButton(
        key: const Key('install-passphrase-check'),
        onPressed: () => _ended(null),
        child: const Text('Check again'),
      ),
      onRefused: (why) {
        setState(() => _problem = why);
        _ended(null);
      },
    );
  }
}
