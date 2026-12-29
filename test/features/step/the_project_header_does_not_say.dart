import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/ui/machine_project_page.dart';

/// Usage: the project header does not say {'not on this machine'}
Future<void> theProjectHeaderDoesNotSay(WidgetTester tester, String words) async {
  expect(find.byType(MachineProjectPage), findsOneWidget);
  expect(find.descendant(of: find.byType(MachineProjectPage), matching: find.textContaining(words)), findsNothing);
}
