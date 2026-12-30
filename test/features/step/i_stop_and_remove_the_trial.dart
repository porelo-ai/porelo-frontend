import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I stop and remove the trial
///
/// From the review where its trial stands, or from the refusal where only that is offered.
Future<void> iStopAndRemoveTheTrial(WidgetTester tester) async {
  final refused = find.byKey(const Key('trial-refused-end'));
  final button = refused.evaluate().isNotEmpty ? refused : find.byKey(const Key('review-trial-end'));
  await tester.ensureVisible(button);
  await World.settle(tester);
  await tester.tap(button);
  await World.settle(tester);
}
