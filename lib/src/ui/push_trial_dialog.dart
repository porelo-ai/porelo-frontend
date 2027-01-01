import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../app/push_trial.dart';
import 'dialog_scroll.dart';
import 'fact_rows.dart';
import 'field_column.dart';
import 'tokens.dart';

/// Asks before a trial of [push] starts on [machine], pinned to [commit]: what it is, how far its source is trusted
/// and how risky it is, what its container holds and lacks, and the command to type into its shell, kept as
/// [command] was. Pressed, [ask] asks the machine whether that start would work, until it is told that the dialog was
/// left; what stands in the way is said here. Returns the command, one argument per element and empty for none, and
/// whether the push moved meanwhile, or null where nothing starts.
Future<TrialAsked?> askToTryThePush(
  BuildContext context, {
  required PendingPush push,
  required String commit,
  required String machine,
  List<String>? command,
  required AskWhetherATrialCanStart ask,
}) => showDialog<TrialAsked>(
  context: context,
  builder: (context) => _TrialDialog(push: push, commit: commit, machine: machine, command: command, ask: ask),
);

class _TrialDialog extends StatefulWidget {
  const _TrialDialog({
    required this.push,
    required this.commit,
    required this.machine,
    this.command,
    required this.ask,
  });

  final PendingPush push;
  final String commit;
  final String machine;
  final List<String>? command;
  final AskWhetherATrialCanStart ask;

  @override
  State<_TrialDialog> createState() => _TrialDialogState();
}

class _TrialDialogState extends State<_TrialDialog> {
  late final _command = TextEditingController(text: (widget.command ?? const <String>[]).join('\n'));

  /// Why the command as typed is not kept or typed; null while it can be.
  String? _refused;

  /// What stands in the way of the start, as the machine last said it; null before it was asked and while it is.
  TrialHeld? _held;

  /// Completed once the dialog is left, which ends the question at the machine; null while none is out.
  Completer<void>? _asking;

  /// Whether the dialog was left or closed itself: [mounted] stays true while it fades out.
  bool _left = false;

  /// Takes the command, unless an argument holds what the shell would act on, and asks the machine before it starts.
  Future<void> _start() async {
    final command = trialCommandFrom(_command.text);
    final refused = trialCommandRefused(command);
    if (refused != null) {
      setState(() => _refused = refused);
      return;
    }
    final asking = Completer<void>();
    setState(() {
      _asking = asking;
      _held = null;
    });
    Object came;
    try {
      came = await widget.ask(asking.future);
    } on Exception catch (error) {
      came = error;
    }
    if (_left || !mounted) return;
    switch (readTrialCheck(came, machine: widget.machine)) {
      case TrialCanStart():
        _close((command: command, moved: false));
      case TrialCheckMoved():
        _close((command: command, moved: true));
      case final TrialHeld held:
        setState(() {
          _asking = null;
          _held = held;
        });
    }
  }

  void _close(TrialAsked asked) {
    _left = true;
    // Taken away by itself, never whatever else lies over it.
    Navigator.of(context).removeRoute(ModalRoute.of(context)! as ModalRoute<TrialAsked>, asked);
  }

  void _leave() {
    _left = true;
    if (_asking case final asking? when !asking.isCompleted) asking.complete();
  }

  @override
  void dispose() {
    _leave();
    _command.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final push = widget.push;
    final short = widget.commit.substring(0, 7);
    final warning = trialWarning(push);
    return PopScope(
      onPopInvokedWithResult: (popped, _) {
        if (popped) _leave();
      },
      child: AlertDialog(
        title: const Text('Run its tests in a container of its own'),
        content: SizedBox(
          width: Sizes.dialog,
          child: DialogScroll(
            child: FieldColumn(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'On ${widget.machine}, a new container is made from the project\'s image, holding $short of '
                      '"${push.subject}", the commit you reviewed. You then work in its shell.',
                      key: const Key('trial-what'),
                    ),
                    const SizedBox(height: Space.small),
                    FactRows(
                      facts: <Fact>[
                        Fact('Source level', Text(trialSourceLevel(push), key: const Key('trial-source-level'))),
                        Fact('Risk class', Text(trialRiskClass(push), key: const Key('trial-risk-class'))),
                      ],
                    ),
                    const SizedBox(height: Space.small),
                    Text(
                      warning.words,
                      key: warning.strong ? const Key('trial-warning') : const Key('trial-caution'),
                      style: warning.strong ? text.titleSmall : null,
                    ),
                    const SizedBox(height: Space.small),
                    Text(
                      'It has no task secrets or vault credentials and no agent, and, as the machine promises for a '
                      'no-agent start, no MCP, no right, and nothing it does reaches the gate.',
                      key: const Key('trial-isolation'),
                    ),
                  ],
                ),
                TextField(
                  key: const Key('trial-command'),
                  controller: _command,
                  minLines: 2,
                  maxLines: 6,
                  readOnly: _asking != null,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                  onChanged: (_) {
                    if (_refused != null) setState(() => _refused = null);
                  },
                  decoration: InputDecoration(
                    labelText: 'Build or test command, one argument per line',
                    helperText:
                        'Typed into its shell without Enter, so you run it. Kept for this project on this machine; '
                        'empty keeps none.',
                    helperMaxLines: 3,
                    errorText: _refused,
                    errorMaxLines: 4,
                  ),
                ),
                if (_asking != null)
                  const ScrolledTo(
                    key: Key('trial-asking'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: Space.small,
                      children: [
                        LinearProgressIndicator(minHeight: Sizes.progressBar),
                        Text('Wait for the machine to say whether work can start.'),
                      ],
                    ),
                  ),
                if (_held case final held?) ScrolledTo(key: const Key('trial-held'), child: _Held(held)),
              ],
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            key: const Key('trial-not-now'),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Not now'),
          ),
          FilledButton(
            key: const Key('trial-start'),
            onPressed: _asking == null ? () => unawaited(_start()) : null,
            child: const Text('Start it'),
          ),
        ],
      ),
    );
  }
}

/// What stands in the way of the start, in a box as the start form's.
class _Held extends StatelessWidget {
  const _Held(this.held);

  final TrialHeld held;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Space.normal),
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outlineVariant, width: Sizes.divider),
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(Radii.small),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.tight,
        children: [
          Text(held.words),
          if (held.cause.isNotEmpty) Text(held.cause, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}
