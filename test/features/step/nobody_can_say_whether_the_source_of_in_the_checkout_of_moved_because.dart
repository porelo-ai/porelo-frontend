import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: nobody can say whether the source of {'vendor/lib'} in the checkout of {'shop'} moved because {'it is down'}
Future<void> nobodyCanSayWhetherTheSourceOfInTheCheckoutOfMovedBecause(
  WidgetTester tester,
  String directory,
  String repository,
  String why,
) async {
  World.backend.sources.move(repository, directory, moved: null, why: why);
}
