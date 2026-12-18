import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/installation_commands.dart';
import 'package:porelo_frontend/src/app/machines.dart';

const _host = Machine(
  name: 'alpha',
  socketPath: '/unused',
  host: 'person@alpha.example.org',
  remoteSocket: '/run/user/1000/porelo/porelod.sock',
  kind: 'host',
);

const _wsl = Machine(name: 'Ubuntu', socketPath: '', kind: 'wsl', distribution: 'Ubuntu');

void main() {
  // Harm: a person types a line that runs on the wrong machine, or not as root, and changes nothing or the wrong thing.
  test('each machine gets the line that runs the entry as root where the person types', () {
    final here = Machine.local();
    expect(
      consoleCommand(here, const InstallFeature('forge')),
      here.isThisComputer
          ? 'pkexec /usr/libexec/porelo-host/installation install forge'
          : 'sudo /usr/libexec/porelo-host/installation install forge',
    );
    expect(consoleCommand(_host, const RemoveFeature('kvm')), 'sudo /usr/libexec/porelo-host/installation remove kvm');
    expect(
      consoleCommand(_wsl, const InstallFeature('forge', person: 'alice')),
      'wsl.exe -d Ubuntu -u root --exec /usr/libexec/porelo-host/installation install forge --person alice',
    );
    expect(
      setupRemovalCommand(Machine.local()),
      '${Machine.local().isThisComputer ? 'pkexec' : 'sudo'} /usr/libexec/porelo-host/installation remove --with-setup',
    );
    expect(setupRemovalCommand(_host), 'sudo /usr/libexec/porelo-host/installation remove --with-setup');
    expect(
      setupRemovalCommand(_wsl),
      'wsl.exe -d Ubuntu -u root --exec /usr/libexec/porelo-host/installation remove --with-setup',
    );
  });
}
