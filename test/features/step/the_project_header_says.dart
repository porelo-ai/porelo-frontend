import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/ui/machine_project_page.dart';

/// Usage: the project header says {'worked on with Porelo’s own settings'}
Future<void> theProjectHeaderSays(WidgetTester tester, String words) async {
  expect(find.descendant(of: find.byType(MachineProjectPage), matching: find.textContaining(words)), findsWidgets);
}
