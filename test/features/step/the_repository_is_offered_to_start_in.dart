import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../support/world.dart';

/// Usage: the repository {'units4j'} is offered to start in
Future<void> theRepositoryIsOfferedToStartIn(WidgetTester tester, String repository) async {
  await World.toStartStep(tester, StartPage.repository);
  if (World.starting.project?.name == defaultProject) {
    await World.tapInView(tester, 'start-way before');
    expect(find.byKey(ValueKey<String>('default-repository $repository')), findsOneWidget);
    return;
  }
  expect(
    World.ofTheProjectChosen(tester, repository),
    isNotNull,
    reason: '$repository is not offered as a place to work',
  );
}
