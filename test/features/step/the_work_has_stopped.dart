import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the work {'porelo-checkout-shell'} has stopped
///
/// Work a person took part in: the start of an unattended run is followed on its own page.
Future<void> theWorkHasStopped(WidgetTester tester, String work) async {
  World.theWorkIs(work, activity: '', running: false, mode: 'AGENT');
  await World.settle(tester);
}
