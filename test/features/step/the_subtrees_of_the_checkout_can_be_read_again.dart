import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the subtrees of the checkout can be read again
Future<void> theSubtreesOfTheCheckoutCanBeReadAgain(WidgetTester tester) async {
  World.backend.sources.failing.remove('Subtrees');
}
