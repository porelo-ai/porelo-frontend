import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/host_token_sources.dart';
import 'setup_parts.dart';
import 'tokens.dart';

/// What each source of a forge token answered for a host, and the way on from each.
class HostTokenPanel extends StatelessWidget {
  /// Shows [step], in short where [isShort].
  const HostTokenPanel({required this.step, this.onUnlock, this.isShort = false, super.key});

  /// The step shown.
  final HostTokenStep step;

  /// Opens this computer's Porelo-Vault in a terminal, where this computer offers it.
  final VoidCallback? onUnlock;

  /// Whether a token that was found is all that is said, without every other source's answer.
  final bool isShort;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: step,
    builder: (context, _) {
      final answers = step.answers;
      final offered = step.offered;
      final found = isShort && !step.onlyTyped ? offered : null;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.small,
        children: [
          if (step.asking) Text('Reaching ${step.host} and asking where a token is…'),
          if (found != null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CheckLine(
                  mark: CheckMark.passed,
                  words: 'A token is in ${_within(found.name)}',
                  wordsKey: const Key('token-found'),
                ),
                if (!step.given)
                  CheckLine(
                    mark: CheckMark.toCome,
                    words: '${step.host} has no token yet',
                    wordsKey: const Key('token-missing'),
                  ),
              ],
            )
          else if (answers != null)
            for (final answer in answers)
              ListTile(
                key: Key('token-source ${answer.source.name}'),
                contentPadding: EdgeInsets.zero,
                leading: Icon(switch (answer.state) {
                  TokenSourceState.found => Icons.check_circle_outline,
                  TokenSourceState.none => Icons.remove_circle_outline,
                  TokenSourceState.failed => Icons.error_outline,
                }),
                title: Text(answer.name),
                subtitle: Text(answer.words),
              ),
          if (answers != null && offered == null)
            const Text('No source holds a token now. Each line above says why, and what to do.'),
          if (step.problem case final problem?) Text(problem, key: const Key('token-problem')),
          if (step.given) Text('${step.host} took the token.', key: const Key('token-given')),
          if (step.hearing) _running(Text('Asking ${step.host} what it says now that it has the token…')),
          Wrap(
            spacing: Space.small,
            runSpacing: Space.small,
            children: [
              if (offered != null && !step.given)
                FilledButton(
                  key: const Key('token-give'),
                  onPressed: step.giving || step.asking ? null : () => unawaited(step.giveFrom(offered)),
                  // While it runs it keeps its colour: greyed, it read as a button that had simply stopped working.
                  style: step.giving
                      ? FilledButton.styleFrom(
                          disabledBackgroundColor: Theme.of(context).colorScheme.primary,
                          disabledForegroundColor: Theme.of(context).colorScheme.onPrimary,
                        )
                      : null,
                  child: step.giving
                      ? _running(
                          Text('Handing the token to ${step.host}…'),
                          colour: Theme.of(context).colorScheme.onPrimary,
                        )
                      : Text(
                          step.onlyTyped
                              ? "Type the owner's token…"
                              : 'Give it the token from ${_within(offered.name)}',
                        ),
                ),
              if (found == null || step.problem != null)
                OutlinedButton(
                  key: const Key('token-ask-again'),
                  onPressed: step.asking || step.giving ? null : () => unawaited(step.ask()),
                  child: const Text('Ask again'),
                ),
              if (found == null &&
                  onUnlock != null &&
                  answers?.any((each) => each.source == TokenSource.declared && each.state != TokenSourceState.found) ==
                      true)
                OutlinedButton(onPressed: onUnlock, child: const Text("Open this computer's Porelo-Vault")),
            ],
          ),
        ],
      );
    },
  );

  /// A source's name inside a sentence.
  static String _within(String name) => name[0].toLowerCase() + name.substring(1);

  Widget _running(Widget words, {Color? colour}) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: Space.small,
    children: [
      SizedBox.square(
        dimension: Sizes.mark,
        child: CircularProgressIndicator(strokeWidth: Sizes.spinnerStroke, color: colour),
      ),
      Flexible(child: words),
    ],
  );
}
