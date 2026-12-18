import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the source of {'vendor/lib'} in the checkout of {'shop'} moved on
Future<void> theSourceOfInTheCheckoutOfMovedOn(WidgetTester tester, String directory, String repository) async {
  World.backend.sources.move(repository, directory, moved: true);
}
