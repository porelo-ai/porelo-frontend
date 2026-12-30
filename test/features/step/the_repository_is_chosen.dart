import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../support/world.dart';

/// Usage: the repository {'payments-api'} is chosen
Future<void> theRepositoryIsChosen(WidgetTester tester, String repository) async {
  await World.toStartStep(tester, StartPage.repository, mayBeHeld: true);
  final chosen = World.ofTheProjectChosen(tester, repository);
  if (chosen == null) {
    // Work that goes on has nothing to choose: the repository is read in the review, without a way to change it.
    await World.toStartStep(tester, StartPage.review);
    if (World.starting.project?.name != defaultProject) {
      final first = tester.widget<InkWell>(find.byKey(const ValueKey<String>('wizard-step 1')));
      expect(first.onTap, isNull);
    }
  } else {
    expect(chosen, isTrue);
  }
  expect(find.textContaining(repository), findsWidgets, reason: 'and it can be read there');
}
