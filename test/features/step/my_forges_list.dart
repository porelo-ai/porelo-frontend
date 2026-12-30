import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: my forges list {'acme/api, acme/web'}
Future<void> myForgesList(WidgetTester tester, String names) async {
  const id = 'start-forge-repository ';
  final rows = find.byWidgetPredicate(
    (each) => switch (each.key) {
      ValueKey<String>(:final value) => value.startsWith(id),
      _ => false,
    },
  );
  expect(
    [for (final each in tester.widgetList(rows)) (each.key! as ValueKey<String>).value.substring(id.length)],
    [for (final each in names.split(',')) each.trim()],
  );
}
