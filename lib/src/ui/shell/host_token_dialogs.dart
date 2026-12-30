import 'package:material_ui/material_ui.dart';

import '../../app/forge_tokens.dart';
import '../../app/host_token_sources.dart';
import '../../app/session.dart';
import '../host_token_panel.dart';
import '../tokens.dart';
import '../unlock_terminal.dart';

/// Shows the token's own page for [host]: every source of [step] with what it answered. [onUnlock] opens this
/// computer's vault, null where it has none, after which [step] asks again where [stillHere] says the window is still there.
Future<void> showHostTokenPage(
  BuildContext context,
  HostTokenStep step, {
  required String host,
  required String forge,
  required bool Function() stillHere,
  required Future<void> Function()? onUnlock,
}) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    key: const Key('organization.tokenPage'),
    title: ListenableBuilder(
      listenable: step,
      builder: (context, _) => Text(giveTokenTitle(host, forge, theOwners: step.onlyTyped)),
    ),
    content: SizedBox(
      width: Sizes.dialog,
      child: SingleChildScrollView(
        child: ListenableBuilder(
          listenable: step,
          builder: (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            spacing: Space.normal,
            children: [
              HostTokenPanel(
                step: step,
                onUnlock: onUnlock == null
                    ? null
                    : () async {
                        await onUnlock();
                        if (!stillHere() || !context.mounted) return;
                        await step.ask(stillHere: () => stillHere() && context.mounted);
                      },
              ),
              if (step.giving || step.hearing)
                Text(
                  'Close leaves the hand-over running; once it ends, $host\'s row says whether it still waits for '
                  'its token.',
                  key: const Key('organization.tokenPage.runsOn'),
                ),
            ],
          ),
        ),
      ),
    ),
    actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close'))],
  ),
);

/// The terminal a token is fed in: opened by [open] under [context], as a dialog the person types into.
TokenFeedTerminal feedTokenInATerminal(BuildContext context, {required OpenTerminal? open}) =>
    ({required title, required explanation, required machine, required command, required completed}) async {
      var lastSaid = '';
      final end = await runInATerminal(
        context,
        lastLine: (line) => lastSaid = line,
        title: title,
        explanation: explanation,
        machine: machine,
        command: command,
        open: open,
        echo: false,
        completed: completed,
        answersForTheWindow: true,
      );
      return (started: end.started, code: end.code, lastLine: lastSaid);
    };
