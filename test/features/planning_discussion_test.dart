// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import './step/a_backend_with_planning.dart';
import './step/the_app_is_running.dart';
import './step/i_open_the_planning_board.dart';
import './step/i_offer_the_idea_for_discussion.dart';
import './step/the_discussions_start_says.dart';
import './step/i_start_the_discussion_with_the_agent.dart';
import './step/the_planner_was_asked_to_discuss_the_idea_with_the_agent.dart';
import './step/the_window_asked_its_machine_to_start_no_ordered_task.dart';
import './step/i_turn_the_discussions_start_away.dart';
import './step/no_discussion_is_started.dart';
import './step/the_windows_log_is_kept.dart';
import './step/the_windows_log_says_nothing_of.dart';
import './step/no_notice_says_a_start_was_refused.dart';

void main() {
  group('''Discuss an idea with an agent from the planning board''', () {
    Future<void> bddSetUp(WidgetTester tester) async {
      await aBackendWithPlanning(tester);
      await theAppIsRunning(tester);
      await iOpenThePlanningBoard(tester);
    }

    testWidgets('''The person picks the agent and the discussion reads every repository, read only''', (tester) async {
      await bddSetUp(tester);
      await iOfferTheIdeaForDiscussion(tester, 'Let the board show who is at work');
      await theDiscussionsStartSays(tester, 'every repository of the project, read only');
      await iStartTheDiscussionWithTheAgent(tester, 'other-agent');
      await thePlannerWasAskedToDiscussTheIdeaWithTheAgent(tester, 'other-agent');
      await theWindowAskedItsMachineToStartNoOrderedTask(tester);
    });
    testWidgets('''Turning the discussion's Start away starts nothing''', (tester) async {
      await bddSetUp(tester);
      await iOfferTheIdeaForDiscussion(tester, 'Let the board show who is at work');
      await iTurnTheDiscussionsStartAway(tester);
      await noDiscussionIsStarted(tester);
    });
    testWidgets('''A discussion Start turned away is neither logged as refused nor noticed''', (tester) async {
      await bddSetUp(tester);
      await theWindowsLogIsKept(tester);
      await iOfferTheIdeaForDiscussion(tester, 'Let the board show who is at work');
      await iTurnTheDiscussionsStartAway(tester);
      await theWindowsLogSaysNothingOf(tester, 'was refused');
      await noNoticeSaysAStartWasRefused(tester);
    });
  });
}
