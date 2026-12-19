import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

import '../support/world.dart';

/// Usage: I choose no project for it
Future<void> iChooseNoProjectForIt(WidgetTester tester) => World.chooseWhereItRuns(tester, project: defaultProject);
