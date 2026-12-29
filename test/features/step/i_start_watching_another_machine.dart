import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';
import 'i_open_the_machine_dialog.dart';

/// Usage: I start watching another machine
///
/// One another program connects already, so nothing runs ssh.
Future<void> iStartWatchingAnotherMachine(WidgetTester tester) async {
  await iOpenTheMachineDialog(tester);
  await World.tapInView(tester, 'machine-other-ways');
  await World.tapInView(tester, 'machine-place forwarded');
}
