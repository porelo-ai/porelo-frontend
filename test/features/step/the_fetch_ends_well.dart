import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the fetch ends well
Future<void> theFetchEndsWell(WidgetTester tester) async {
  // What git would have done: the refspec's destination in the folder `-C` names, at the commit waiting.
  final terminal = World.terminals.last;
  final command = terminal.command;
  final folder = command[command.indexOf('-C') + 1];
  final refspec = command.last;
  World.refsHere['$folder ${refspec.substring(refspec.indexOf(':') + 1)}'] = World.backend.theGate.pending.first.commit;
  terminal
    ..prints('From ssh://build-01/srv/checkout/.porelo/mirror\r\n')
    ..endsWith(0);
  await World.settle(tester);
}
