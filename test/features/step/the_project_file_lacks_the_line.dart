import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the project file lacks the line {'signed: true'}
Future<void> theProjectFileLacksTheLine(WidgetTester tester, String line) async {
  World.planning.projectFileLacks['checkout'] = [line];
}
