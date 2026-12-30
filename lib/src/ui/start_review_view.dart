import 'package:material_ui/material_ui.dart';

import 'start_parts.dart';
import 'tokens.dart';

/// One answer of the start's review: what was asked, and what was answered.
typedef Answer = ({String asked, String answer});

/// The answers of one step on the start's review: a card of rows, with what the person has to know before the start.
class ReviewedStep extends StatelessWidget {
  /// Constructor taking the answers and what is to be known of them.
  const ReviewedStep({required this.answers, this.notes = const <String>[], this.whole = const <String>{}, super.key});

  /// The answers, in the order they were asked.
  final List<Answer> answers;

  /// What holds nothing but is read before the start, such as what it costs.
  final List<String> notes;

  /// What was asked of the answers that wrap until they are whole, where another ends after two lines.
  final Set<String> whole;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.tight,
      children: <Widget>[
        StartCard(
          padding: const EdgeInsets.symmetric(vertical: Space.tight),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (final (at, each) in answers.indexed) ...<Widget>[
                if (at > 0) const Divider(height: Sizes.divider),
                MergeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.wide, vertical: Space.small),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      spacing: Space.normal,
                      children: <Widget>[
                        SizedBox(
                          width: Sizes.reviewAsked,
                          child: Text(each.asked, style: text.bodySmall),
                        ),
                        Expanded(
                          child: Text(
                            each.answer,
                            key: ValueKey<String>('start-answer ${each.asked}'),
                            // A prompt of any length leaves the start on the screen; it is read whole in its step.
                            maxLines: whole.contains(each.asked) ? null : 2,
                            overflow: whole.contains(each.asked) ? null : TextOverflow.ellipsis,
                            style: text.bodyLarge,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        for (final note in notes) Text(note, style: text.bodySmall),
      ],
    );
  }
}
