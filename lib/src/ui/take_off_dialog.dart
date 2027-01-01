import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/take_off.dart';
import '../app/take_off_words.dart';
import 'dialog_scroll.dart';
import 'password_field.dart';
import 'setup_parts.dart';
import 'tokens.dart';

/// What the dialog that takes Porelo off says of the machine beside the machine's own answer.
@immutable
class TakeOffSubject {
  /// Constructor taking the machine's name, the line that says which it is, and what goes and stays with it.
  const TakeOffSubject({
    required this.name,
    required this.line,
    this.inOrganization = false,
    this.hasRow = true,
    this.otherRows,
    this.isVm = false,
    this.called,
    this.markOf,
  });

  /// What a person calls a task of an account, as [TakeOffWords.called] takes it.
  final String? Function(String task, {String? account, String? project})? called;

  /// The sign of a task that runs or ran with less protection, drawn beside the line that names it; null draws none.
  final Widget Function(String task, {String? account, String? project})? markOf;

  /// The machine's name.
  final String name;

  /// Which machine it is, in one line.
  final String line;

  /// Whether the organization has an entry of it.
  final bool inOrganization;

  /// Whether its row goes from this window, as every one but this computer's does.
  final bool hasRow;

  /// The accounts the other rows of it are watched as, or a row's name where its account is not known; these rows go
  /// with it. Null for none.
  final List<String> Function()? otherRows;

  /// Whether it is a Lima VM.
  final bool isVm;
}

/// Opens the dialog that takes Porelo off a machine by [run], which it ends with itself.
Future<void> openTakeOffDialog(BuildContext context, {required TakeOff run, required TakeOffSubject subject}) =>
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => TakeOffDialog(run: run, subject: subject),
    );

/// Says from a machine's own answer what taking Porelo off it loses, takes away and leaves, and does it.
class TakeOffDialog extends StatefulWidget {
  /// Constructor taking the run and the machine it is about.
  const TakeOffDialog({required this.run, required this.subject, super.key});

  /// Asks the machine and takes Porelo off; ended with this dialog.
  final TakeOff run;

  /// Which machine it is.
  final TakeOffSubject subject;

  @override
  State<TakeOffDialog> createState() => _TakeOffDialogState();
}

class _TakeOffDialogState extends State<TakeOffDialog> {
  TakeOff get _run => widget.run;

  @override
  void initState() {
    super.initState();
    unawaited(_run.look());
  }

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _run,
    builder: (context, _) {
      final running = _run.step == TakeOffStep.running;
      final words = _run.shown == null ? null : TakeOffWords(_run.shown!.answer, called: widget.subject.called);
      final theme = Theme.of(context);
      final red = theme.colorScheme.error;
      return PopScope(
        canPop: !running,
        child: AlertDialog(
          title: const Text('Take Porelo off this machine'),
          content: SizedBox(
            width: Sizes.startWizard,
            child: DialogScroll(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: Space.fieldGroup,
                children: [
                  Text(widget.subject.line, key: const Key('take-off-machine')),
                  if (_run.onlyAccount case final account? when _run.step != TakeOffStep.off)
                    Text(
                      'Only the account $account: the other accounts there keep Porelo.',
                      key: const Key('take-off-account'),
                    ),
                  if (_run.answerIsNew)
                    Text(
                      'The machine changed after this was shown, so nothing was taken off. This is what is so now: '
                      'read it and decide again.',
                      key: const Key('take-off-new'),
                      style: TextStyle(color: red),
                    ),
                  if (_run.problem case final problem?)
                    SelectableText(
                      problem,
                      key: const Key('take-off-problem'),
                      style: TextStyle(color: red),
                    ),
                  ...switch (_run.step) {
                    TakeOffStep.asking => [ShortWait('Asking ${widget.subject.name} what this means…')],
                    TakeOffStep.login => [
                      RootLogin(machine: widget.subject.name, onGiven: (login) => unawaited(_run.lookAs(login))),
                    ],
                    TakeOffStep.password => [
                      AdministratorPassword(
                        machine: widget.subject.name,
                        onGiven: (password) => unawaited(_run.look(password: password)),
                      ),
                    ],
                    TakeOffStep.shown when words != null => _shown(context, words),
                    TakeOffStep.running => [
                      LongWork(
                        title: _run.listsOnly ? 'Taking the machine off the lists' : 'Taking Porelo off the machine',
                        now: _run.said.lastOrNull,
                        nowKey: const Key('take-off-now'),
                      ),
                    ],
                    TakeOffStep.off => [Text(_offWords, key: const Key('take-off-done'))],
                    TakeOffStep.stopped || TakeOffStep.shown => const <Widget>[],
                  },
                  if (_run.step != TakeOffStep.shown && _run.said.isNotEmpty)
                    Folded(
                      what: 'what the machine said',
                      foldKey: const Key('take-off-said'),
                      child: ShellLines(_run.said.join('\n')),
                    ),
                  if (_run.mayForgetOnly)
                    const Text(
                      'Remove it from the lists only takes this machine off your list and the organization’s. Porelo, '
                      'the accounts and all work stay on the machine.',
                      key: Key('take-off-lists-only-words'),
                    ),
                ],
              ),
            ),
          ),
          actions: _actions(context, words),
        ),
      );
    },
  );

  String get _offWords => _run.listsOnly
      ? 'It was removed from the lists only. Porelo, the accounts and all work stay on the machine.'
      : _run.onlyAccount == null
      ? 'Porelo was taken off. The machine itself stays yours.'
      : 'Porelo was taken off the account ${_run.onlyAccount}. The other accounts keep it.';

  List<Widget> _shown(BuildContext context, TakeOffWords words) {
    final red = Theme.of(context).colorScheme.error;
    final alone = _run.onlyAccount != null;
    return [
      if (words.blocks.isNotEmpty)
        _part(context, 'This is only on this machine', words.blocks, red, [
          for (final line in words.blockLines)
            if (line.about case final about?)
              widget.subject.markOf?.call(about.task, account: about.account, project: about.project)
            else
              null,
        ]),
      if (words.using.isNotEmpty) _part(context, 'Others still use Porelo here', words.using, red),
      // It comes off the others first, one by one; the whole goes once one account is left.
      if (words.others.isNotEmpty)
        Wrap(
          spacing: Space.small,
          runSpacing: Space.small,
          children: [
            for (final account in words.others)
              OutlinedButton(
                key: ValueKey('take-off-account-only $account'),
                onPressed: () => unawaited(_run.choose(account)),
                child: Text('Take it off $account only…'),
              ),
          ],
        ),
      _part(context, 'This is lost for good', [
        ...words.lost,
        if (_run.takesIdentity) ?TakeOffWords.identity(kept: _run.identityKept),
      ], red),
      _part(context, 'This goes', [
        ...words.goes,
        if (widget.subject.inOrganization && !alone) 'The machine’s entry in the organization',
        if (alone)
          for (final row in _run.rows) '${row.name}, the row of this account in this window'
        else ...[
          if (widget.subject.hasRow) 'The machine’s row in this window',
          for (final account in widget.subject.otherRows?.call() ?? const <String>[])
            'This machine’s entry for the account $account, in this window’s list',
        ],
      ]),
      _part(context, 'This stays', [
        alone
            ? 'Porelo for the other accounts, and everything they share'
            : 'The machine, with every account and package that was there before Porelo',
        ...words.stays,
        if (widget.subject.isVm) 'The VM itself, in Lima',
        if (!alone) ?words.undoStays,
      ]),
      if (_run.mayUndo)
        CheckboxListTile(
          key: const Key('take-off-undo'),
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: _run.undoes,
          onChanged: (value) => _run.undo(too: value ?? false),
          title: Text(words.undo!),
          subtitle: const Text('Left alone, the machine stays closed as it is now. Undone, it is less safe.'),
        ),
      Folded(
        what: 'what runs on the machine',
        foldKey: const Key('take-off-line'),
        child: ShellLines(_run.line ?? '', key: const Key('take-off-line-words')),
      ),
    ];
  }

  /// [lines] under [title], each with its one of [marks] beside it, where it has any.
  Widget _part(BuildContext context, String title, List<String> lines, [Color? color, List<Widget?>? marks]) =>
      lines.isEmpty
      ? const SizedBox.shrink()
      : Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: color)),
            const SizedBox(height: Space.tight),
            for (final (at, line) in lines.indexed)
              if (marks?[at] case final mark?)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Flexible(child: Text('•  $line')),
                    mark,
                  ],
                )
              else
                Text('•  $line'),
          ],
        );

  List<Widget> _actions(BuildContext context, TakeOffWords? words) {
    final scheme = Theme.of(context).colorScheme;
    final running = _run.step == TakeOffStep.running;
    final close = TextButton(
      key: const Key('take-off-close'),
      onPressed: running ? null : () => Navigator.pop(context),
      child: Text(_run.step == TakeOffStep.off ? 'Close' : 'Cancel'),
    );
    if (_run.step == TakeOffStep.off) {
      return [
        close,
        if (_run.onlyAccount != null)
          FilledButton(
            key: const Key('take-off-next'),
            onPressed: () => unawaited(_run.choose(null)),
            child: const Text('Go on with the machine'),
          ),
      ];
    }
    final todo = _run.step == TakeOffStep.shown ? words?.todo : null;
    return [
      if (todo != null) Text(todo, key: const Key('take-off-todo')),
      close,
      if (_run.mayForgetOnly)
        OutlinedButton(
          key: const Key('take-off-lists-only'),
          onPressed: () => unawaited(_run.leaveTheLists()),
          child: const Text('Remove it from the lists only'),
        ),
      if (_run.onlyAccount != null)
        TextButton(
          key: const Key('take-off-whole'),
          onPressed: _run.step == TakeOffStep.asking || running ? null : () => unawaited(_run.choose(null)),
          child: const Text('Back to the whole machine'),
        ),
      if (_run.step == TakeOffStep.stopped || todo != null)
        OutlinedButton(
          key: const Key('take-off-again'),
          onPressed: () => unawaited(_run.look()),
          child: const Text('Ask again'),
        ),
      FilledButton(
        key: const Key('take-off-go'),
        style: FilledButton.styleFrom(backgroundColor: scheme.error, foregroundColor: scheme.onError),
        onPressed: _run.mayGo ? () => unawaited(_run.go()) : null,
        child: const Text('Take Porelo off'),
      ),
    ];
  }
}
