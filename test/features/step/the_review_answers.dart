import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the review answers {'Machine, Project'}
Future<void> theReviewAnswers(WidgetTester tester, String asked) async {
  final answers = tester.widgetList<Text>(
    find.byWidgetPredicate((each) => each.key.toString().contains('start-answer ')),
  );
  expect(
    [for (final each in answers) (each.key! as ValueKey<String>).value.replaceFirst('start-answer ', '')].join(', '),
    asked,
  );
}
