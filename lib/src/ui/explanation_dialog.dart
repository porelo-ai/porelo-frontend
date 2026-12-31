import 'package:material_ui/material_ui.dart';

import 'dialog_scroll.dart';
import 'tokens.dart';

/// What the `i` beside one thing of a page opens: its parts, each a heading and its words.
class ExplanationDialog extends StatelessWidget {
  /// Constructor taking what is explained, the parts, and the key of the button that closes it.
  const ExplanationDialog({required this.title, required this.parts, required this.closeKey, super.key});

  /// What is explained.
  final String title;

  /// The parts, in the order they are read.
  final List<({String title, String words})> parts;

  /// The automation target of *Close*.
  final Key closeKey;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(title),
    content: SizedBox(
      width: Sizes.dialog,
      child: DialogScroll(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: Space.small,
          children: <Widget>[
            for (final part in parts)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(part.title, style: Theme.of(context).textTheme.titleSmall),
                  Text(part.words),
                ],
              ),
          ],
        ),
      ),
    ),
    actions: <Widget>[
      TextButton(key: closeKey, onPressed: () => Navigator.of(context).pop(), child: const Text('Close')),
    ],
  );
}
