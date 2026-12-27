import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';
import 'i_begin_removing_the_credential.dart';

/// Usage: I remove the credential {'key-github'}
Future<void> iRemoveTheCredential(WidgetTester tester, String id) async {
  await iBeginRemovingTheCredential(tester, id);
  await tester.tap(find.byKey(const Key('remove-confirm')));
  await World.settle(tester);
}
