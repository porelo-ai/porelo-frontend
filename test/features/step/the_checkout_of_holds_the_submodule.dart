import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the checkout of {'shop'} holds the submodule {'docs/theme'}
Future<void> theCheckoutOfHoldsTheSubmodule(WidgetTester tester, String repository, String directory) async {
  World.backend.sources.holdASubmodule(repository, directory);
}
