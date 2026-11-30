import 'package:flutter_test/flutter_test.dart';

import 'the_trial_start_answers_the_task_holding.dart';

/// Usage: the trial start answers the task {'checkout-2'} holding {'9a3c1f2e4b5d6a7c8e9f0a1b2c3d4e5f6a7b8c9d'}, listed nowhere
///
/// An answer whose task the machine's list does not show.
Future<void> theTrialStartAnswersTheTaskHoldingListedNowhere(WidgetTester tester, String task, String commit) =>
    answer(tester, task, commit);
