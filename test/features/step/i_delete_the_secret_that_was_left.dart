import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: I delete the secret that was left
Future<void> iDeleteTheSecretThatWasLeft(WidgetTester tester) async {
  await World.tapInView(tester, 'remove-left');
}
