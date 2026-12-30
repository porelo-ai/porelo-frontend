import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the trial is asked about with the source level {'unknown'} and the risk class {'unknown'}, under the warning
Future<void> theTrialIsAskedAboutWithTheSourceLevelAndTheRiskClassUnderTheWarning(
  WidgetTester tester,
  String level,
  String risk,
) async {
  expect(tester.widget<Text>(find.byKey(const Key('trial-source-level'))).data, level);
  expect(tester.widget<Text>(find.byKey(const Key('trial-risk-class'))).data, risk);
  expect(find.byKey(const Key('trial-warning')), findsOneWidget);
  // What the container lacks is said before it is made, whatever the levels.
  expect(
    tester.widget<Text>(find.byKey(const Key('trial-isolation'))).data,
    allOf(contains('no task secrets or vault credentials'), contains('no agent'), contains('reaches the gate')),
  );
}
