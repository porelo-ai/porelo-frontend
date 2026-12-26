// Linux: the paths are this system's.
@Tags(['linux'])
library;

import 'package:porelo_host/porelo_host.dart';
import 'package:test/test.dart';

void main() {
  // Harm: a token reaches whoever answers at the host's address, another account or verb there, or a command line.
  test('org refresh pins the host, goes as root and holds public values only', () {
    const config = '/config/porelo/ssh/alpha.conf';
    final arguments = organizationRefreshArguments(
      hostName: 'alpha',
      config: config,
      environment: {'XDG_CONFIG_HOME': '/config'},
    );
    expect(arguments.take(3), ['/usr/bin/ssh', '-F', config]);
    expect(arguments, containsAll(['StrictHostKeyChecking=yes', 'UserKnownHostsFile="$config.known_hosts"']));
    expect(arguments.sublist(arguments.length - 3), [
      '--',
      'root@alpha',
      'env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin LANG=C.UTF-8 /usr/sbin/porelo-host org refresh',
    ]);
    expect(
      () => organizationRefreshArguments(hostName: 'alpha', config: '/elsewhere/alpha.conf'),
      throwsA(isA<HostFilesRefused>()),
    );
  });

  // Harm: the first token of a new host, which has made no account yet, needs a master nobody can raise, and never goes.
  test('the token to org refresh goes on its own connection, no master asked for', () {
    final arguments = organizationRefreshArguments(
      hostName: 'alpha',
      config: '/config/porelo/ssh/alpha.conf',
      environment: {'XDG_CONFIG_HOME': '/config'},
    );
    expect(arguments, containsAll(['ControlMaster=no', 'ControlPath=none', 'ProxyCommand=none']));
    expect(arguments, isNot(contains('ProxyCommand=false')));
  });

  // Harm: a name that is no variable's leaves the token in the environment of what is started.
  test('a variable that is no plain name is refused', () {
    expect(() => EnvironmentCentralToken(r'X;touch $HOME/y'), throwsFormatException);
  });
}
