import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../app/source_problems.dart';
import '../app/start_sources.dart';
import '../app/start_work.dart';
import 'missing_credentials_view.dart';
import 'tokens.dart';

/// What the machine found of the repositories chosen, each kind of problem once, with the way that works below it.
class SourceProblemsView extends StatefulWidget {
  /// Constructor taking the start, and what its repositories were chosen from.
  const SourceProblemsView({required this.starting, required this.sources, this.missing, super.key});

  /// The start being made.
  final StartWork starting;

  /// What its repositories were chosen from; null where no key can be offered.
  final StartSources? sources;

  /// Where a credential the machine lacks is stored, and how; null where that is said elsewhere on the step.
  final ({String machine, Future<void> Function(MissingCredential missing)? store})? missing;

  @override
  State<SourceProblemsView> createState() => _SourceProblemsViewState();
}

class _SourceProblemsViewState extends State<SourceProblemsView> {
  @override
  void initState() {
    super.initState();
    unawaited(widget.sources?.readTheKeys());
  }

  @override
  Widget build(BuildContext context) {
    final problems = sourceProblems(widget.starting.sources, widget.starting.checkOf);
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable?>[widget.sources?.keys]),
      builder: (context, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.normal,
        children: <Widget>[
          for (final (at, each) in problems.indexed)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: Space.small,
              children: <Widget>[
                Text(
                  each.words,
                  key: ValueKey<String>('start-sources-said $at'),
                  style: TextStyle(color: each.check.ready ? scheme.tertiary : scheme.error),
                ),
                ..._overSsh(each),
                if (widget.missing case final way? when each.missing.isNotEmpty)
                  MissingCredentials(missing: each.missing, machine: way.machine, onStore: way.store),
              ],
            ),
        ],
      ),
    );
  }

  /// The way over SSH for those a key of the machine serves, and what is missing for the others.
  List<Widget> _overSsh(SourceProblem problem) {
    final from = widget.sources;
    final way = from?.overSshFor(problem, widget.starting.sshOf);
    if (from == null || way == null) return const <Widget>[];
    final (:served, :lacking) = way;
    final names = namesTogether(<String>[
      for (final each in problem.of)
        if (served.containsKey(each.address)) each.takes,
    ]);
    return <Widget>[
      if (served.isNotEmpty)
        FilledButton(
          key: const Key('start-over-ssh'),
          onPressed: () {
            from.reachOver(served);
            widget.starting.reachOver(served);
          },
          child: Text(
            served.length < problem.of.length
                ? 'Use SSH for $names'
                : served.length == 1
                ? 'Use SSH for this repository'
                : 'Use SSH for these repositories',
          ),
        ),
      if (lacking.isNotEmpty)
        Text(
          'This machine holds no SSH key that may fetch and push at ${namesTogether(lacking)}. Add one under Credentials on this machine, or '
          'one that may push over ${problem.overTheWeb}, then start again.',
          key: const Key('start-no-ssh-key'),
        ),
    ];
  }
}
