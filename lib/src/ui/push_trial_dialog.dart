import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../app/push_trial.dart';
import 'dialog_scroll.dart';
import 'fact_rows.dart';
import 'field_column.dart';
import 'tokens.dart';

/// Asks before a trial of [push] starts on [machine], pinned to [commit]: what it is, how far its source is trusted
/// and how risky it is, what its container holds and lacks, and the command to type into its shell, kept as
/// [command] was. Returns the command, one argument per element and empty for none, or null where nothing starts.
Future<List<String>?> askToTryThePush(
  BuildContext context, {
  required PendingPush push,
  required String commit,
  required String machine,
  List<String>? command,
}) => showDialog<List<String>>(
  context: context,
  builder: (context) => _TrialDialog(push: push, commit: commit, machine: machine, command: command),
);

class _TrialDialog extends StatefulWidget {
  const _TrialDialog({required this.push, required this.commit, required this.machine, this.command});

  final PendingPush push;
  final String commit;
  final String machine;
  final List<String>? command;

  @override
  State<_TrialDialog> createState() => _TrialDialogState();
}

class _TrialDialogState extends State<_TrialDialog> {
  late final _command = TextEditingController(text: (widget.command ?? const <String>[]).join('\n'));

  /// Why the command as typed is not kept or typed; null while it can be.
  String? _refused;

  /// Takes the command, unless an argument holds what the shell would act on.
  void _start() {
    final command = trialCommandFrom(_command.text);
    final refused = trialCommandRefused(command);
    if (refused != null) {
      setState(() => _refused = refused);
      return;
    }
    Navigator.of(context).pop(command);
  }

  @override
  void dispose() {
    _command.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final push = widget.push;
    final short = widget.commit.substring(0, 7);
    final warning = trialWarning(push);
    return AlertDialog(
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
        FilledButton(key: const Key('trial-start'), onPressed: _start, child: const Text('Start it')),
      ],
    );
  }
}
