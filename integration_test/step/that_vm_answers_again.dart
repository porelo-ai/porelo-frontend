import 'package:flutter_test/flutter_test.dart';

import '../support/lima_run.dart';
import '../support/story_play.dart';

/// Usage: that VM answers again
Future<void> thatVmAnswersAgain(WidgetTester tester) =>
    played(tester, 'lima-again The VM answers again', () => untilTheVmAnswers(tester, const Duration(minutes: 3)));
