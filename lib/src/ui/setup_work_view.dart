import 'package:material_ui/material_ui.dart';

import '../app/setup_work.dart';
import 'tokens.dart';

/// What a [SetupWork] is doing now, and what its last action said.
class WorkSaid extends StatelessWidget {
  /// Constructor taking the work; [phaseBelow] shows a phase under the action's own words instead of in their place.
  const WorkSaid(this.work, {this.phaseBelow = false, super.key});

  /// The work.
  final SetupWork work;

  /// Whether the phase stands under what is being done.
  final bool phaseBelow;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      if (work.doing case final doing?) ...<Widget>[
        const SizedBox(height: Space.normal),
        Row(
          children: <Widget>[
            const SizedBox.square(
              dimension: Sizes.mark,
              child: CircularProgressIndicator(strokeWidth: Sizes.spinnerStroke),
            ),
            const SizedBox(width: Space.small),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    phaseBelow || work.progress == null ? doing : _progressWords(work.progress!),
                    key: const Key('setup-doing'),
                  ),
                  if (work.progress case final progress? when phaseBelow) ...<Widget>[
                    const SizedBox(height: Space.tight),
                    Text(progress.phase, key: const Key('setup-progress')),
                  ],
                ],
              ),
            ),
          ],
        ),
      ],
      if (work.said case final said?) ...<Widget>[
        const SizedBox(height: Space.normal),
        SelectableText(
          said,
          key: const Key('setup-said'),
          style: TextStyle(color: work.saidIsBad ? Theme.of(context).colorScheme.error : null),
        ),
      ],
    ],
  );

  static String _progressWords(SetupProgress progress) {
    final done = progress.done;
    if (done == null) return '${progress.phase}…';
    const mb = 1024 * 1024;
    final total = progress.total;
    return '${progress.phase}: ${done ~/ mb}${total == null ? '' : ' of ${total ~/ mb}'} MB';
  }
}
