import 'package:flutter_test/flutter_test.dart';

import '../support/remote.dart';

/// Usage: the machine lists {'e2e-default'} in default
Future<void> theMachineListsInDefault(WidgetTester tester, String name) async {
  final listed = await onTheTestMachine('PATH="\$HOME/.local/bin:\$PATH"; porelo project default list --json');
  expect(defaultListed(listed).where((each) => each == name), hasLength(1), reason: listed);
}
