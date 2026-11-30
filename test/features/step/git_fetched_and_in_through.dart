import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_host/porelo_host.dart' show quoteForAShell;

import '../support/world.dart';

/// Usage: git fetched {'ssh://build/srv/checkout/.porelo/mirror'} and {'+refs/porelo/incoming/migrate:refs/remotes/porelo/migrate'} in {'/home/me/checkout'} through {'ssh -F /home/me/porelo configs/build.config'}
Future<void> gitFetchedAndInThrough(WidgetTester tester, String url, String refspec, String folder, String ssh) async {
  // The card's config whole, quoted for the shell git runs ssh through, and only through the card's own master.
  final config = ssh.substring('ssh -F '.length);
  expect(World.terminals.map((each) => gitOf(each.command)), <List<String>>[
    <String>[
      '-C',
      folder,
      '-c',
      'core.sshCommand=ssh -F ${quoteForAShell(config)} -o ControlMaster=no -o ProxyCommand=false',
      'fetch',
      url,
      refspec,
    ],
  ]);
}
