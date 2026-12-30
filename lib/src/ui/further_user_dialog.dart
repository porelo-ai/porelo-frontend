import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/drive_setup.dart';
import '../app/further_user.dart';
import '../app/machines.dart';
import '../app/session.dart';
import 'dialog_scroll.dart';
import 'drive_steps.dart';
import 'host_key_dialog.dart';
import 'password_field.dart';
import 'setup_parts.dart';
import 'setup_work_view.dart';
import 'tokens.dart';
import 'typed_terminal.dart';

/// Adds a further user to a machine by [run], and answers the machine it is watched as, or null where none was added.
Future<Machine?> openFurtherUserDialog(BuildContext context, {required FurtherUser run, OpenTerminal? openTerminal}) =>
    showDialog<Machine>(
      context: context,
      barrierDismissible: false,
      builder: (_) => FurtherUserDialog(run: run, openTerminal: openTerminal),
    );

/// Names a further user, makes its account by the setup script, whose command it shows, and has its vault made.
class FurtherUserDialog extends StatefulWidget {
  /// Constructor taking the run and how a terminal is opened.
  const FurtherUserDialog({required this.run, this.openTerminal, super.key});

  /// Makes the account; ended with this dialog.
  final FurtherUser run;

  /// How a terminal is opened; null means a real pty.
  final OpenTerminal? openTerminal;

  @override
  State<FurtherUserDialog> createState() => _FurtherUserDialogState();
}

class _FurtherUserDialogState extends State<FurtherUserDialog> {
  FurtherUser get _run => widget.run;

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  /// Whether the terminal makes the vault now.
  bool _typing = false;

  /// Why the login typed was not taken, or null.
  String? _loginRefused;

  /// What goes on once a login or sudo's password is given.
  late void Function() _waiting = _add;

  void _add() {
    _waiting = _add;
    unawaited(_run.add((check) => mounted ? confirmHostKey(context, check) : Future.value(false)));
  }

  void _look() {
    if (_run.busy || _run.line == null || _run.preview.isNotEmpty) return;
    _waiting = _look;
    unawaited(_run.look());
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _run,
    builder: (context, _) {
      final ready = _run.ready;
      final problem = _run.problem;
      return PopScope(
        canPop: _run.mayLeave && !_typing,
        child: AlertDialog(
          title: Text('Add a user to ${_run.machineName}'),
          content: SizedBox(
            width: Sizes.dialog,
            child: DialogScroll(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: Space.fieldGroup,
                children: ready == null ? _asked(problem) : _made(ready),
              ),
            ),
          ),
          actions: [
            if (ready == null) ...[
              TextButton(
                key: const Key('further-user-cancel'),
                onPressed: _run.mayLeave ? () => Navigator.pop(context) : null,
                child: const Text('Cancel'),
              ),
              FilledButton(
                key: const Key('further-user-go'),
                onPressed: _run.busy || _run.wantsLogin || _run.wantsPassword || problem != null ? null : _add,
                child: const Text('Add the user'),
              ),
            ] else
              FilledButton(
                key: const Key('further-user-done'),
                onPressed: _run.busy || _typing ? null : () => Navigator.pop(context, ready),
                child: const Text('Open it'),
              ),
          ],
        ),
      );
    },
  );

  List<Widget> _asked(String? problem) => [
    const Text(
      'Porelo’s setup script makes an account there beside the others, with its own tasks and a vault of its own. This '
      'window watches it as a machine of its own.',
    ),
    TextField(
      key: const Key('further-user-name'),
      enabled: !_run.busy,
      onChanged: (value) => _run.ask(user: value),
      decoration: const InputDecoration(labelText: 'The user that runs work'),
    ),
    TextField(
      key: const Key('further-user-machine'),
      enabled: !_run.busy,
      onChanged: (value) => _run.ask(name: value),
      decoration: const InputDecoration(labelText: 'What this window calls it'),
    ),
    if (problem != null && problem.isNotEmpty)
      Text(
        problem,
        key: const Key('further-user-problem'),
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    if (_run.wantsLogin)
      RootLogin(
        machine: _run.machineName,
        onGiven: (login) {
          final refused = _run.takeLogin(login);
          setState(() => _loginRefused = refused);
          if (refused == null) _waiting();
        },
      ),
    if (_loginRefused case final why?) Text(why, style: TextStyle(color: Theme.of(context).colorScheme.error)),
    if (_run.wantsPassword)
      AdministratorPassword(
        machine: _run.machineName,
        onGiven: (password) {
          _run.give(password);
          _waiting();
        },
      ),
    if (_run.raisedTo case final people?)
      Text(
        'The server is set up for $people people first, since it shares its memory by their number.',
        key: const Key('further-user-people'),
      ),
    // Folded anew for another user: what the script would do is asked for one.
    Folded(
      key: ValueKey('further-user-runs ${_run.user}'),
      what: 'what runs on the machine',
      foldKey: const Key('further-user-line'),
      onOpened: _look,
      child: _run.line == null
          ? const Text('Name the user first.')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: Space.small,
              children: [
                ShellLines(_run.line!, key: const Key('further-user-line-words')),
                if (_run.preview.isNotEmpty) ...[
                  const Text('It would do this:'),
                  ShellLines(_run.preview.join('\n'), key: const Key('further-user-preview')),
                ],
                const Text('Then this window lets your SSH key in for the new account and logs in with it.'),
              ],
            ),
    ),
    if (_run.output.isNotEmpty)
      Folded(
        what: 'what the machine said',
        foldKey: const Key('further-user-output'),
        child: ShellLines(_run.output.join('\n')),
      ),
    WorkSaid(_run),
  ];

  List<Widget> _made(Machine ready) => [
    Text('${_run.user.trim()} runs work there now. ${_run.account.readiness}', key: const Key('further-user-ready')),
    if (_run.account.doctorFound case final found?) ShellLines(found.join('\n')),
    Text(
      'Its credentials live in a vault of its own, made with a passphrase you choose. You type it into the terminal '
      'below: it goes straight to the machine and never through this window. It can also be made later.',
      style: Theme.of(context).textTheme.bodySmall,
    ),
    TypedTerminal(
      task: 'vault',
      machine: ready,
      command: () => _run.vaultCommand,
      openTerminal: widget.openTerminal,
      openWords: 'Open a terminal to make the vault',
      enabled: !_run.busy && !(_run.hasVault ?? false),
      onOver: (_) => unawaited(_run.checkVault()),
      onRuns: (runs) => setState(() => _typing = runs),
    ),
    if (_typing) const TerminalHoldsOpen(),
    WorkSaid(_run),
  ];
}

/// Sets the person's encrypted drive up in their account on a machine, which [find] asks the machine for.
Future<void> openDriveDialog(
  BuildContext context, {
  required String machine,
  required Future<DriveSetup> Function() find,
  OpenTerminal? openTerminal,
}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => DriveDialog(machine: machine, find: find, openTerminal: openTerminal),
);

/// The drive's steps, once the machine said whether its client is there already.
class DriveDialog extends StatefulWidget {
  /// Constructor taking the machine's name, what finds the account's drive there, and how a terminal is opened.
  const DriveDialog({required this.machine, required this.find, this.openTerminal, super.key});

  /// The machine's name.
  final String machine;

  /// Asks the machine which account this window uses there; throws where it does not say.
  final Future<DriveSetup> Function() find;

  /// How a terminal is opened; null means a real pty.
  final OpenTerminal? openTerminal;

  @override
  State<DriveDialog> createState() => _DriveDialogState();
}

class _DriveDialogState extends State<DriveDialog> {
  DriveSetup? _drive;
  String? _problem;

  /// Whether the terminal signs in now.
  bool _typing = false;

  @override
  void initState() {
    super.initState();
    unawaited(_look());
  }

  Future<void> _look() async {
    setState(() => _problem = null);
    try {
      final drive = _drive ?? await widget.find();
      if (!mounted) {
        if (_drive == null) drive.dispose();
        return;
      }
      setState(() => _drive = drive);
      await drive.look();
    } on Exception catch (error) {
      if (mounted) setState(() => _problem = '$error');
    }
  }

  @override
  void dispose() {
    _drive?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_drive]),
    builder: (context, _) {
      final drive = _drive;
      final looked = drive?.looked ?? false;
      final failed = _problem != null || drive != null && !looked && !drive.busy;
      final mayClose = !_typing && (!looked || !drive!.busy);
      return PopScope(
        // Until the machine said what is there it is only asked, so leaving cuts nothing off.
        canPop: mayClose,
        child: AlertDialog(
          title: Text('Your encrypted drive on ${widget.machine}'),
          content: SizedBox(
            width: Sizes.dialog,
            child: DialogScroll(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (looked)
                    DriveSteps(
                      drive: drive!,
                      openTerminal: widget.openTerminal,
                      onRuns: (runs) => setState(() => _typing = runs),
                    )
                  else if (failed)
                    SelectableText(
                      _problem ?? drive?.said ?? '',
                      key: const Key('drive-problem'),
                      style: TextStyle(color: Theme.of(context).colorScheme.error),
                    )
                  else
                    ShortWait('Asking ${widget.machine} whether Tresorit is there already…'),
                  if (_typing) const TerminalHoldsOpen(),
                ],
              ),
            ),
          ),
          actions: [
            if (failed)
              OutlinedButton(
                key: const Key('drive-again'),
                onPressed: () => unawaited(_look()),
                child: const Text('Ask again'),
              ),
            TextButton(
              key: const Key('drive-close'),
              onPressed: mayClose ? () => Navigator.pop(context) : null,
              child: const Text('Close'),
            ),
          ],
        ),
      );
    },
  );
}
