import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the machine {'elsewhere'} has the checkout {'/home/me/src/tools'} on {'feature/x'} of {'git@example.org:acme/tools.git'}
Future<void> theMachineHasTheCheckoutOnOf(
  WidgetTester tester,
  String machine,
  String folder,
  String branch,
  String origin,
) async {
  expect(machine, 'elsewhere', reason: 'the other machine of this world');
  World.elsewhere
    ..theProjectsItHas = List.of(World.backend.theProjectsItHas)
    ..sources.putACheckout(folder, branch: branch, origin: origin);
}
