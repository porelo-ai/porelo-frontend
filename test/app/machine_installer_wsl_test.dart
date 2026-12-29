import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/add_machine.dart';
import 'package:porelo_frontend/src/app/connection_trial.dart' show Trial;
import 'package:porelo_frontend/src/app/machine_install.dart';
import 'package:porelo_frontend/src/app/machine_installer.dart';

import '../features/support/world.dart' show FakeTunnels;

/// What the installation in a WSL distribution consists of. No script is carried here, so it stops before it runs.
void main() {
  Future<MachineInstall> begun(String login) async {
    final adding = AddMachine(place: MachinePlace.here)
      ..name = 'work'
      ..wantAgent('porelo-agent-pi', wanted: true);
    addTearDown(adding.dispose);
    final install = MachineInstaller(
      trying: (_) async => const Trial(reached: false, words: ''),
      countKeyslots: (_) async => null,
      tunnels: FakeTunnels(),
    ).inWsl(adding, distribution: 'Ubuntu-26.04', login: login);
    addTearDown(install.dispose);
    await install.goOn();
    return install;
  }

  // Harm: the passphrase is typed into another distribution than Porelo was installed in, or that one is watched.
  test('the passphrase is asked for in the distribution, and that one is the machine added', () async {
    final install = await begun('rowan');
    late List<String> asked;
    await install.way!((command) async {
      asked = command;
      return 0;
    });
    expect(asked, ['wsl.exe', '-d', 'Ubuntu-26.04', '--exec', 'porelo', 'setup']);
    final machine = install.start!.machineFor(1000);
    expect((machine.name, machine.kind, machine.distribution), ('work', 'wsl', 'Ubuntu-26.04'));
    expect((install.start!.account, install.start!.asRoot), ('rowan', null));
  });

  // Harm: an account is made that this window does not reach, or tasks run as root.
  test('for root nothing is installed', () async {
    final install = await begun('root');
    expect((install.moment, install.run), (InstallMoment.stopped, null));
    expect(install.problem, contains('/etc/wsl.conf'));
  });
}
