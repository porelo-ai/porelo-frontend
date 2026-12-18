import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

import '../support/world.dart';

/// Usage: the checkout of {'shop'} holds the subtree {'vendor/lib'} from {'https://example.org/lib.git'} found by {'remote'}
Future<void> theCheckoutOfHoldsTheSubtreeFromFoundBy(
  WidgetTester tester,
  String repository,
  String directory,
  String address,
  String foundBy,
) async {
  World.backend.sources.hold(
    repository,
    Subtree(
      directory: directory,
      address: address,
      addressFrom: foundBy,
      remote: foundBy == 'remote' ? 'lib' : null,
      branch: 'main',
      split: 'split-of-$directory',
      squashed: true,
      moved: false,
    ),
  );
}
