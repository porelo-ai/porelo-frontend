import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

import '../support/world.dart';

/// Usage: the checkout of {'shop'} holds the subtree {'vendor/lib'} added without squash
Future<void> theCheckoutOfHoldsTheSubtreeAddedWithoutSquash(
  WidgetTester tester,
  String repository,
  String directory,
) async {
  World.backend.sources.hold(
    repository,
    Subtree(
      directory: directory,
      address: 'https://example.org/$directory.git',
      addressFrom: 'kept',
      branch: 'main',
      split: 'split-of-$directory',
      squashed: false,
      moved: false,
    ),
  );
}
