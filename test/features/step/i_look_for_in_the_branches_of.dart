import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I look for {'dev'} in the branches of {'acme/api'}
Future<void> iLookForInTheBranchesOf(WidgetTester tester, String words, String name) async {
  await World.tapInView(tester, 'start-source-branch https://github.com/$name.git');
  await tester.enterText(find.byKey(const Key('start-branches-search')), words);
  await World.settle(tester);
}
