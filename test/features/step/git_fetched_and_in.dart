import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: git fetched {'ssh://porelo@build-01/srv/checkout/.porelo/mirror'} and {'+refs/porelo/incoming/migrate:refs/remotes/porelo/migrate'} in {'/home/me/checkout'}
Future<void> gitFetchedAndIn(WidgetTester tester, String url, String refspec, String folder) async {
  // One git, never a shell: the address and the refspec each one argument of their own, in the folder chosen.
  expect(World.terminals.map((each) => gitOf(each.command)), <List<String>>[
    <String>['-C', folder, 'fetch', url, refspec],
  ]);
}
