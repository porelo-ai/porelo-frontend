import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Usage: my forges list {'acme/api, acme/web'}
Future<void> myForgesList(WidgetTester tester, String names) async {
  final rows = find.byWidgetPredicate(
    (each) => each is CheckboxListTile && '${each.key}'.contains('start-forge-repository '),
  );
  expect(
    [for (final each in tester.widgetList<CheckboxListTile>(rows)) (each.title! as Text).data],
    [for (final each in names.split(',')) each.trim()],
  );
}
