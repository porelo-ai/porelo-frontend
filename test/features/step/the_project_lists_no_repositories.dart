import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the project lists no repositories
Future<void> theProjectListsNoRepositories(WidgetTester tester) async {
  expect(find.byKey(const Key('project-repositories')), findsNothing);
  expect(find.byKey(const Key('project-repositories-not-carried')), findsNothing);
  expect(find.byKey(const Key('repository default')), findsNothing);
}
