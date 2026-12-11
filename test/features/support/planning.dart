import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_planning/planning_fake.dart';
import 'package:porelo_planning/src/planning.dart';

import 'world.dart';

/// An independently mutable snapshot, with the exact design story set.
///
/// ST291 waits in Backlog with all its issues there, as the planner derives an open story's state from its issues: the
/// scenarios that start its work or move it need a waiting story. [storyBuilt] puts the story under building instead,
/// its first two issues in Implementing, for the scenarios that move those issues.
Map<String, dynamic> planningFixture({bool storyBuilt = false}) {
  final board = mockPlanningBoard();
  // The Reworking rule names the agents a rework may run with, as a planner's project file gives them; the screen's
  // board names none, which leaves its Rework dialog nothing to send.
  for (final rule in planningMaps(board, 'work').where((rule) => rule['state'] == 'Reworking')) {
    rule['models'] = <String, dynamic>{'pi': 'z-ai/glm-5.3-flash'};
  }
  final story = planningMaps(board, 'stories').singleWhere((story) => story['id'] == 'ST291');
  story['state'] = storyBuilt ? 'Implementing' : 'Backlog';
  for (final issue in planningMaps(story, 'issues').where((issue) => {'B540', 'B541'}.contains(issue['id']))) {
    issue['state'] = storyBuilt ? 'Implementing' : 'Backlog';
  }
  return board;
}

/// Puts the story [id] of [board] and every issue of it in [state], as the planner serves a story that stands where
/// all its issues do.
void planningStoryStands(Map<String, dynamic> board, String id, String state) {
  final story = planningMaps(board, 'stories').singleWhere((story) => story['id'] == id);
  story['state'] = state;
  for (final issue in planningMaps(story, 'issues')) {
    issue['state'] = state;
  }
}

/// The planning one machine serves: the screen's stand-in, which also warns of a story's running work before a move
/// and, once the move is confirmed, stops that run and names its tasks at work, as the planner does.
class WindowPlanningSource extends MockPlanningSource {
  /// Takes the machine's name.
  WindowPlanningSource(super.label);

  /// Each discussion the planner was asked for, by the agent and model the person chose, in order; the planner starts
  /// the task itself.
  final List<({String? agent, String? model})> discussionsAsked = [];

  @override
  Future<PlanningDiscussion> discussIdea(String project, String idea, {String? agent, String? model}) async {
    discussionsAsked.add((agent: agent, model: model));
    final discussion = await super.discussIdea(project, idea, agent: agent, model: model);
    final offer = discussion.start.offer;
    // Read as the screen reads the planner's answer, so a start the planner could not send is refused here too.
    final start = switch ((discussionRefusal, discussionWaits)) {
      (final (String, String) refusal?, _) => {
        'offer': offer,
        'key': offer,
        'state': PlanningStartState.refused.name,
        'refusal': {'name': refusal.$1, 'parameters': <String, String>{}, 'detail': refusal.$2},
      },
      (_, final waits?) => {
        'offer': offer,
        'key': offer,
        'state': PlanningStartState.waiting.name,
        'waitsOn': waits.name,
      },
      _ => null,
    };
    return start == null ? discussion : PlanningDiscussion(discussion.task, PlanningStartedTask.from(start));
  }

  /// The name and words Porelo refuses every discussion's start with from now on, as the planner answers it; checked
  /// before [discussionWaits]; null leaves the start as the planner's stand-in answers it.
  (String, String)? discussionRefusal;

  /// What every discussion's start waits for in Porelo from now on, as the planner answers it, asking again by
  /// itself; null leaves the start as the planner's stand-in answers it.
  PlanningStartWait? discussionWaits;

  /// The board the planner's store holds once a save is refused, as after a push one repository refused; null leaves
  /// the board as it was.
  Map<String, dynamic>? heldWhenRefused;

  /// Stops the task of a container on the machine, as the planner stops a task through Porelo itself; null leaves the
  /// machine's tasks as they are.
  void Function(String container)? stopsContainer;

  @override
  Future<StoryWorkStatus> stopStoryWork(String project, String story, {String? run}) async {
    final stories = planningMaps(board(project), 'stories').where((each) => each['id'] == story);
    for (final each in stories) {
      if (each['work'] case final Map<String, dynamic> work) {
        for (final task in _atWork(work)) {
          stopsContainer?.call(task['containerId'] as String);
        }
      }
    }
    return super.stopStoryWork(project, story, run: run);
  }

  /// Each run a confirmed save stopped, as the save named it.
  final List<Map<String, dynamic>> stopped = [];

  /// Each resend and drop of a held save this planner was asked for, as `resend <save>` or `drop <save>`, in order.
  final List<String> heldSaveCalls = [];

  /// What the planner refuses the next resend of a held save with, keeping the save; null where it resends it.
  PlanningRefusal? resendRefusal;

  /// Keeps [save] held on [project]'s board, as the planner's outbox keeps a group it could not write, and tells the
  /// screen with a new board.
  void holdSave(String project, Map<String, dynamic> save) {
    final next = Map<String, dynamic>.of(board(project));
    next['heldSaves'] = [...?(next['heldSaves'] as List?), save];
    next['revision'] = '${next['revision']}:held';
    push(project, next);
  }

  /// Answers [project]'s board without the held save [id], as the planner does once the tracker holds what the save
  /// would write, and tells the screen with a new board.
  void settleSave(String project, String id) {
    final next = Map<String, dynamic>.of(board(project));
    next['heldSaves'] = [
      for (final save in (next['heldSaves'] as List?) ?? const <Object>[])
        if ((save as Map)['id'] != id) save,
    ];
    next['revision'] = '${next['revision']}:settled';
    push(project, next);
  }

  /// Puts a story [id] on [project]'s board whose page is [link], shaped as the board's first story, and tells the
  /// screen with a new board.
  void addStory(String project, String id, String link) {
    final next = Map<String, dynamic>.of(board(project));
    final stories = [...(next['stories'] as List)].cast<Map<String, dynamic>>();
    stories.add({...stories.first, 'id': id, 'title': 'A story of its own', 'link': link, 'issues': <Object>[]});
    next['stories'] = stories;
    next['revision'] = '${next['revision']}:story';
    push(project, next);
  }

  /// Takes [save] off [project]'s board, as the outbox does once the group is written or dropped, with a new revision.
  String _release(String project, String save) {
    final next = Map<String, dynamic>.of(board(project));
    final held = [...?(next['heldSaves'] as List?)].cast<Map<String, dynamic>>();
    if (!held.any((each) => each['id'] == save)) throw mockRefusal('NoSuchSave', {'save': save});
    next['heldSaves'] = [
      for (final each in held)
        if (each['id'] != save) each,
    ];
    next['revision'] = '${next['revision']}:released';
    push(project, next);
    return next['revision'] as String;
  }

  @override
  Future<String> resendSave(String project, String save) async {
    heldSaveCalls.add('resend $save');
    if (resendRefusal case final refusal?) throw refusal;
    return _release(project, save);
  }

  @override
  Future<void> dropSave(String project, String save) async {
    heldSaveCalls.add('drop $save');
    _release(project, save);
  }

  @override
  Future<PlanningMovePreview> previewMoves(String project, List<PlanningMove> moves) async {
    final preview = await super.previewMoves(project, moves);
    final running = [
      for (final MapEntry(key: story, value: work) in _running(project, moves).entries)
        PlanningMoveWarning.from({
          'kind': PlanningMoveWarning.runningWork,
          'item': story,
          'run': work['run'],
          'tasks': [for (final task in _atWork(work)) task['task']],
        }),
    ];
    return PlanningMovePreview(
      revision: preview.revision,
      digest: preview.digest,
      targets: preview.targets,
      issues: preview.issues,
      warnings: [...preview.warnings, ...running],
    );
  }

  @override
  Future<PlanningMoveResult> saveMoves(
    String project,
    List<PlanningMove> moves,
    Map<String, String> seen, {
    required String digest,
    bool confirm = false,
  }) async {
    final running = _running(project, moves);
    if (running.isNotEmpty && !confirm) {
      throw mockRefusal('org.fuin.porelo.Tasks1.WorkRunning', {
        'story': running.keys.first,
        'detail': 'Work is running; a move that stops it must be confirmed.',
      });
    }
    final PlanningMoveResult reply;
    try {
      reply = await super.saveMoves(project, moves, seen, digest: digest, confirm: confirm);
    } on PlanningRefusal {
      if (heldWhenRefused case final held?) boards[project] = held;
      rethrow;
    }
    if (running.isEmpty) return reply;
    final named = [
      for (final MapEntry(key: story, value: work) in running.entries)
        {
          'story': story,
          'run': work['run'],
          'tasks': [
            for (final task in _atWork(work)) {'task': task['task'], 'containerId': task['containerId']},
          ],
        },
    ];
    // The saved board's copy of each run stops, as the planner records the stop with the save.
    for (final story in planningMaps(board(project), 'stories').where((story) => running.containsKey(story['id']))) {
      if (story['work'] case final Map<String, dynamic> work) {
        work['atWork'] = false;
        for (final task in _atWork(work)) {
          task['atWork'] = false;
        }
      }
    }
    for (final run in named) {
      for (final task in (run['tasks'] as List).cast<Map<String, dynamic>>()) {
        stopsContainer?.call(task['containerId'] as String);
      }
    }
    stopped.addAll(named);
    return PlanningMoveResult.from({'revision': reply.revision, 'moved': reply.moved, 'stopped': named});
  }

  /// The run at work of each story [moves] moves, by story.
  Map<String, Map<String, dynamic>> _running(String project, List<PlanningMove> moves) {
    final ids = {
      for (final move in moves)
        if (move is PlanningStoryMove) move.story,
    };
    return {
      for (final story in planningMaps(board(project), 'stories'))
        if (story['work'] case final Map<String, dynamic> work
            when ids.contains(story['id']) && work['atWork'] == true && _atWork(work).isNotEmpty)
          story['id'] as String: work,
    };
  }

  static List<Map<String, dynamic>> _atWork(Map<String, dynamic> work) => [
    for (final task in (work['tasks'] as List? ?? const []).cast<Map<String, dynamic>>())
      if (task['atWork'] == true) task,
  ];
}

/// Pushes one complete answer for the scenario's known project.
Future<void> pushPlanning(WidgetTester tester, Map<String, dynamic> snapshot) async {
  World.planning.push('checkout', snapshot);
  await World.settle(tester);
}

/// The list of maps held by a snapshot.
List<Map<String, dynamic>> planningMaps(Map<String, dynamic> board, String field) =>
    (board[field] as List<dynamic>).cast<Map<String, dynamic>>();

/// A named planning element, required to exist before reading it.
Finder planningElement(String key) => find.byKey(Key('planning-$key'));

/// Opens the board's search, which the screen shows only once its search button is pressed.
Future<void> openPlanningSearch(WidgetTester tester) async {
  if (planningElement('search').evaluate().isNotEmpty) return;
  final open = planningElement('search-open');
  await tester.ensureVisible(open);
  await tester.tap(open);
  await World.settle(tester);
  expect(planningElement('search'), findsOneWidget);
}

/// The plain text below one known planning element.
String planningText(WidgetTester tester, Finder finder) {
  expect(finder, findsOneWidget);
  return tester
      .widgetList<Text>(find.descendant(of: finder, matching: find.byType(Text), matchRoot: true))
      .map((text) => text.data ?? '')
      .join(' ');
}

/// The pointer held over a planning drop target until a scenario releases it.
TestGesture? planningDrag;
