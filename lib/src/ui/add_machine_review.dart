import 'package:material_ui/material_ui.dart';

import '../app/add_machine.dart';
import '../app/machine_review.dart';
import 'setup_parts.dart';
import 'tokens.dart';

/// The step *Check and start*: every answer once more, and what will run, as [lines]. [password] is the field for the
/// password `sudo` asks for, where it does; [changed] says what was changed before, and [inside] where the rest is.
/// Where [onTakeLines] is given, the person can take the lines and run them; [taken] says that they were, [notTaken] why
/// they were not.
List<Widget> reviewPage(
  BuildContext context,
  AddMachine adding, {
  required String login,
  required String computer,
  required String lines,
  String? vm,
  String inside = 'the VM',
  String? changed,
  Widget? password,
  VoidCallback? onTakeLines,
  bool taken = false,
  String? notTaken,
}) {
  final theme = Theme.of(context);
  final small = theme.textTheme.bodySmall;
  return <Widget>[
    Text(
      '${changed ?? (adding.isForAnOrganization ? 'Until now only its login was changed.' : 'Nothing was changed until now.')} '
      'To change an answer, click its step above.',
      style: small,
    ),
    Material(
      color: theme.colorScheme.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(Radii.small),
      child: Column(
        children: <Widget>[
          for (final (index, row) in reviewOf(
            adding,
            login: login,
            computer: computer,
            vm: vm,
            inside: inside,
          ).indexed) ...<Widget>[
            if (index > 0) const Divider(height: Sizes.divider),
            Padding(
              padding: const EdgeInsets.all(Space.normal),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  SizedBox(
                    width: Sizes.reviewLabel,
                    child: Text(row.label, style: small),
                  ),
                  Expanded(child: Text(row.words, key: Key('review ${row.label}'))),
                ],
              ),
            ),
          ],
        ],
      ),
    ),
    Folded(
      what: adding.place == MachinePlace.here ? 'the lines that will run' : 'what runs on the machine',
      foldKey: const Key('review-show-lines'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.small,
        children: <Widget>[
          ShellLines(lines, key: const Key('review-lines')),
          if (afterTheSetup(adding) case final words?) Text(words, key: const Key('review-after')),
          if (taken)
            const Text('Copied. Run them in a terminal on this Mac, then check again.', key: Key('setup-taken'))
          else if (onTakeLines != null)
            TextButton(key: const Key('setup-copy'), onPressed: onTakeLines, child: const Text('Run the lines myself')),
          if (notTaken != null) Text(notTaken, style: TextStyle(color: theme.colorScheme.error)),
        ],
      ),
    ),
    ?password,
  ];
}
