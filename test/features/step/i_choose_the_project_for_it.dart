import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: I choose the project {'billing'} for it
Future<void> iChooseTheProjectForIt(WidgetTester tester, String project) =>
    World.chooseWhereItRuns(tester, project: project);
