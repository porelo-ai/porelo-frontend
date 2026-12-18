import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';
import 'starting_says_the_host_lacks_for_builds_stored_by.dart';
import 'i_store_the_credential_from_the_start.dart';

/// Usage: I store {'https://ci.example.org/'} on the host from the start
Future<void> iStoreOnTheHostFromTheStart(WidgetTester tester, String address) async {
  await World.toStartStep(tester, StartPage.task);
  askedBeforeStoring = World.backend.canStartAsked;
  await World.tapInView(tester, storeMissingKey(address));
}
