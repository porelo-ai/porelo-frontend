import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'world.dart';

/// The id of the save the planner last held for a change to [story], named as the planner's target, as the steps
/// name it: one [heldSaveOf] gives, or a queued save the planner ended held.
String heldSaveId(String story) => World.planning.heldSaveIdOf(story);

/// The id [heldSaveOf] gives the save it makes for a change to [story].
String _fixtureId(String story) => 'held-$story';

/// A save the planner holds for a change to [story], named as the planner's target: one a window made, which the planner resends, or a halted run's,
/// which it only drops. Its one command was refused for an unreachable forge, twice, the forge answering 502. One that
/// [movesBack] would set the story's status back from where it stands now, as the planner says.
Map<String, dynamic> heldSaveOf(String story, {required bool settledByMaker, bool movesBack = false}) => {
  'id': _fixtureId(story),
  'settledByMaker': settledByMaker,
  'earlier': false,
  'resendable': !settledByMaker,
  'commands': [
    {
      'id': '${_fixtureId(story)}-1',
      'kind': 'SET_FIELDS',
      'target': story,
      'state': 'REFUSED',
      'reason': 'Unreachable',
      'subject': 'the forge did not answer',
    },
  ],
  'reason': 'The forge did not answer the save.',
  'changes': [
    {
      'target': story,
      'field': 'status',
      'now': movesBack ? 'In review' : 'Backlog',
      'nowAt': '2026-11-26T07:00:00Z',
      'saved': 'In analysis',
      if (movesBack) 'movesBack': true,
    },
  ],
  'tries': [
    for (final at in ['07:01', '07:03'])
      {
        'at': '2026-11-26T$at:00Z',
        'result': 'REFUSED',
        'reason': 'Unreachable',
        'answer': {'status': 502, 'text': 'Bad gateway', 'requestId': heldRequestId},
      },
  ],
  'answer': {'status': 502, 'text': 'Bad gateway', 'requestId': heldRequestId},
  // Three identical saves the planner folded into this one line, the newest last and named by the line's id.
  'saves': ['${_fixtureId(story)}-a', '${_fixtureId(story)}-b', _fixtureId(story)],
};

/// The id of the save [heldCreateOf] makes.
const heldCreateId = '77777777-7777-4777-8777-777777777777';

/// The id of its one command, as the planner names a command: its save's id and its place in it.
const heldCreateCommand = '$heldCreateId/0';

/// A save the planner holds that creates the issue [title] in [repository], made in a window: its one try was written
/// in part as far as the tracker said, so whether the issue stands is not known. Where the board holds an issue of
/// that title in that repository, [standing] names it, as the planner does. With [issues], it creates a story of that
/// title with those issues, as an idea taken up does.
Map<String, dynamic> heldCreateOf(String title, {required String repository, String? standing, List<String>? issues}) =>
    {
      'id': heldCreateId,
      'settledByMaker': false,
      'earlier': false,
      'resendable': true,
      'commands': [
        {
          'id': heldCreateCommand,
          'kind': issues == null ? 'CREATE_ISSUE' : 'CREATE_IDEA',
          'target': repository,
          'state': 'HELD',
          'reason': 'PartlySaved',
          'subject': repository,
          'creates': {
            'title': title,
            'issues': ?issues,
            'outcomeKnown': false,
            if (standing != null)
              'standing': {'id': standing, 'title': title, 'link': 'https://example.org/$repository/issues/12'},
          },
        },
      ],
      'reason': 'The tracker did not say whether $repository got the new item; sending it again may make a second one.',
      'changes': <Object>[],
      'tries': [
        {'at': '2026-11-26T07:10:00Z', 'result': 'HELD', 'reason': 'Only part of the save may have been written.'},
      ],
      'saves': [heldCreateId],
    };

/// The request id the forge gave its last answer to a held save.
const heldRequestId = 'req-7f3a';

/// The held saves of [project] as Needs you shows them, among the rows that need the person.
Finder heldSavesInNeedsYou(String project) =>
    find.descendant(of: find.byKey(const Key('open-attention')), matching: find.byKey(Key('held-saves $project')));

/// Presses [action], `resend` or `drop`, on the held save of [story].
Future<void> tapHeldSave(WidgetTester tester, String action, String story) async {
  final button = find.byKey(Key('held-save-$action ${heldSaveId(story)}'));
  await tester.ensureVisible(button);
  await tester.pump();
  await tester.tap(button);
  await World.settle(tester);
}

/// Opens the held save of [story] in place, to its details.
Future<void> openHeldSave(WidgetTester tester, String story) async {
  final open = find.byKey(Key('held-save-open ${heldSaveId(story)}'));
  await tester.ensureVisible(open);
  await tester.pump();
  await tester.tap(open);
  await World.settle(tester);
}
