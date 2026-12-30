import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the repository {'acme/api'} is worked on on {'vm'}
Future<void> theRepositoryIsWorkedOnOn(WidgetTester tester, String repository, String machines) async {
  final row = find.byKey(ValueKey<String>('forge-repository $repository'));
  // The machines' names on its row, and nothing else (walk 10).
  final names = machines.split(',').map((each) => each.trim()).join(', ');
  expect(find.descendant(of: row, matching: find.textContaining('a project on $names ·')), findsOneWidget);
}
