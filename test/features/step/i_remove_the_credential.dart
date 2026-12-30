import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';
import 'i_begin_removing_the_credential.dart';

/// Usage: I remove the credential {'key-github'}
Future<void> iRemoveTheCredential(WidgetTester tester, String id) async {
  await iBeginRemovingTheCredential(tester, id);
  await tester.tap(find.byKey(const Key('remove-confirm')));
  await World.settle(tester);
}
