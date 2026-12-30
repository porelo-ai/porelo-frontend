import 'package:material_ui/material_ui.dart';

import '../../app/settings.dart';
import '../page_explanation.dart';

/// What the page [id] is for, in [parts], above [page]. Its `i` stands on the list titled [title]; where the page has
/// no such list, [ownHead] gives it a head of its own.
class ExplainedPage extends StatelessWidget {
  /// Constructor taking the page, the words about it and what holds whether they are shown.
  const ExplainedPage({
    required this.id,
    required this.title,
    required this.parts,
    required this.page,
    required this.settings,
    this.ownHead = false,
    this.wordsInPage = false,
    super.key,
  });

  /// The page's identity, which the words are kept by.
  final String id;

  /// The list the `i` stands on.
  final String title;

  /// What the page is for, each part under its question.
  final List<({String title, String words})> parts;

  /// The page itself, below the words.
  final Widget page;

  /// What holds whether the words are shown.
  final Settings settings;

  /// Whether the page gets a head of its own.
  final bool ownHead;

  /// Whether the page shows its words itself.
  final bool wordsInPage;

  @override
  Widget build(BuildContext context) => PageExplanationScope(
    title: title,
    id: id,
    settings: settings,
    parts: id == 'forges' || id == 'projects' || id == 'needs-you' ? parts : const [],
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (ownHead) PageHead(title: title, id: id, settings: settings),
        if (!wordsInPage && id != 'forges' && id != 'projects' && id != 'needs-you')
          PageExplanation(key: ValueKey<String>('explanation $id'), id: id, settings: settings, parts: parts),
        Expanded(child: page),
      ],
    ),
  );
}
