import 'package:material_ui/material_ui.dart';

import 'expandable_list_row.dart';
import 'filtered_list_section.dart' show listCardColour;
import 'tokens.dart';
import 'window_size.dart';

/// A project, or a repository or person of one, in a list: its name, one line about it, and what can be done with it.
class ProjectPartRow extends StatelessWidget {
  /// The row of [title], with [chip] and [action] at its end, or under its words where a narrow window has no room.
  const ProjectPartRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.chip,
    this.tone,
    this.action,
    this.menu,
    this.below = const [],
    this.onTap,
    super.key,
  });

  /// What kind of thing it is.
  final IconData icon;

  /// Its name.
  final String title;

  /// What is true of it, in one line.
  final String subtitle;

  /// The one state that stands apart, or null.
  final String? chip;

  /// The word that colors [chip], where it is not its own.
  final String? tone;

  /// The one thing to do next, or null.
  final Widget? action;

  /// Its menu, or null where nothing can be done with it.
  final Widget? menu;

  /// What more it has to say, a line each.
  final List<Widget> below;

  /// Opens it, or null where it has no page.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, room) {
      final beside = WindowSize.chipBeside(room.maxWidth);
      final ends = [if (chip case final words?) StateChip(words, toneWords: tone), ?action];
      final under = [
        if (!beside)
          for (final each in ends) Align(alignment: AlignmentDirectional.centerStart, child: each),
        ...below,
      ];
      return ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: under.isEmpty
            ? Text(subtitle)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                spacing: Space.tight,
                children: [Text(subtitle), ...under],
              ),
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: Space.tight),
        trailing: (!beside || ends.isEmpty) && menu == null
            ? null
            : Row(mainAxisSize: MainAxisSize.min, spacing: Space.small, children: [if (beside) ...ends, ?menu]),
      );
    },
  );
}

/// A titled card of a project page's rows, with what adds to them at the title's end.
class ProjectPartsSection extends StatelessWidget {
  /// The card named [title] with [rows], and [notes] between the two.
  const ProjectPartsSection({
    required this.title,
    required this.rows,
    this.action,
    this.notes = const [],
    this.empty,
    super.key,
  });

  /// What the rows are, with their number.
  final String title;

  /// The rows.
  final List<Widget> rows;

  /// What adds a row, or null.
  final Widget? action;

  /// What has to be known before the rows are read.
  final List<Widget> notes;

  /// What stands in the card without rows; without it there is no card then.
  final String? empty;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shown = rows.isEmpty && empty != null
        ? [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.normal),
              child: Text(empty!),
            ),
          ]
        : rows;
    return Padding(
      padding: const EdgeInsets.only(top: Space.small, bottom: Space.small),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: Sizes.touchTarget),
            child: LayoutBuilder(
              builder: (context, room) => Row(
                children: [
                  Expanded(child: Text(title, style: theme.textTheme.titleMedium)),
                  // Long words of an action wrap in a narrow window instead of leaving it.
                  if (action case final button?)
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: room.maxWidth * Sizes.rowActionsShare),
                      child: button,
                    ),
                ],
              ),
            ),
          ),
          ...notes,
          if (shown.isNotEmpty) ...[
            const SizedBox(height: Space.small),
            Material(
              color: listCardColour(theme.colorScheme),
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                side: BorderSide(color: theme.colorScheme.outlineVariant, width: Space.hairline),
                borderRadius: BorderRadius.circular(Radii.medium),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.normal),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (place, row) in shown.indexed) ...[
                      if (place > 0) const Divider(height: Space.hairline),
                      row,
                    ],
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
