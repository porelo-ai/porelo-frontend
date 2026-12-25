import 'package:flutter/foundation.dart' show Key;
import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

import 'package:porelo_frontend/src/ui/choice_field.dart';

/// Usage: the way of taking part chosen is {'You work with An Agent in its console'}
Future<void> theWayOfTakingPartChosenIs(WidgetTester tester, String label) async {
  await World.toStartStep(tester, StartPage.task);
  final field = tester
      .widgetList<ChoiceField<Object?>>(find.byWidgetPredicate((each) => each is ChoiceField))
      .where((each) => each.id == const Key('start-mode'))
      .single;
  expect(field.choices.where((each) => each.value == field.value).single.label, label);
}
