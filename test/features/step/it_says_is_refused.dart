import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: it says {'telemetry.example.test'} is refused
Future<void> itSaysIsRefused(WidgetTester tester, String host) async {
  // "We said no" and "nobody added it" look identical to a dropped packet, and only one of them
  // is somebody's decision.
  final refused = tester.widgetList<SelectableText>(find.byKey(const Key('refused-host')));
  expect(refused.map((each) => each.data), contains(host));
}
