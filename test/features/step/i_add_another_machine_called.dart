import 'package:flutter_test/flutter_test.dart';

import 'i_add_the_machine.dart';
import 'i_go_on.dart';
import 'i_say_it_is_called.dart';
import 'i_start_watching_another_machine.dart';
import 'the_forwarded_socket_is.dart';

/// Usage: I add another machine called {'elsewhere'}
Future<void> iAddAnotherMachineCalled(WidgetTester tester, String name) async {
  await iStartWatchingAnotherMachine(tester);
  await theForwardedSocketIs(tester, '/tmp/$name.sock');
  await iGoOn(tester);
  await iSayItIsCalled(tester, name);
  await iAddTheMachine(tester);
}
