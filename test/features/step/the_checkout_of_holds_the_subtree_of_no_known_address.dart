import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

import '../support/world.dart';

/// Usage: the checkout of {'shop'} holds the subtree {'vendor/lib'} of no known address
Future<void> theCheckoutOfHoldsTheSubtreeOfNoKnownAddress(
  WidgetTester tester,
  String repository,
  String directory,
) async {
  World.backend.sources.hold(repository, Subtree(directory: directory, split: 'split-of-$directory', squashed: true));
}
