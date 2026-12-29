import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/setup.dart' show OperatingSystem;
import 'package:porelo_frontend/src/app/add_machine.dart';
import 'package:porelo_frontend/src/app/machine_review.dart';
import 'package:porelo_frontend/src/app/machine_setup.dart' show MachineSetupFailed;
import 'package:porelo_frontend/src/app/setup_options.dart';
import 'package:porelo_frontend/src/app/wanted_parts.dart';

void main() {
  const debian = OperatingSystem(id: 'debian', version: '13', name: 'Debian 13', processor: 'x86_64');
  const ubuntu = OperatingSystem(id: 'ubuntu', version: '26.04', name: 'Ubuntu 26.04', processor: 'x86_64');

  AddMachine adding({MachineUse use = MachineUse.ownServer, OperatingSystem system = debian}) => AddMachine()
    ..name = 'build'
    ..address = '203.0.113.10'
    ..login = 'rowan'
    ..use = use
    ..system = system
    ..wantAgent('porelo-agent-pi', wanted: true);

  List<String> options(AddMachine adding, {String login = 'rowan', bool snapshots = false}) =>
      SetupOptions.of(adding, login: login).arguments(snapshots: snapshots);

  Map<String, String> review(AddMachine adding, {String login = 'rowan'}) => {
    for (final row in reviewOf(
      adding,
      login: login,
      computer: 'this Mac',
      vm: 'a new VM on this Mac with 16 GB of memory',
    ))
      row.label: row.words,
  };

  // Harm: the firewall and the SSH settings of a machine somebody works on are changed.
  test('a server is closed only where it is one of the person’s own', () {
    expect(options(adding()), ['--user', 'rowan', '--with', 'porelo-agent-pi', '--close-server']);
    expect(options(adding(use: MachineUse.workedOn)), isNot(contains('--close-server')));
    expect(options(adding(use: MachineUse.organization)), isNot(contains('--close-server')));
    for (final place in [MachinePlace.here, MachinePlace.thisLinux]) {
      expect(options(adding()..place = place), isNot(contains('--close-server')), reason: place.name);
    }
  });

  // Harm: the page before the start promises something else than what runs.
  test('what the page says about SSH and the firewall is what the options do', () {
    for (final use in [MachineUse.workedOn, MachineUse.ownServer]) {
      final machine = adding(use: use);
      final closes = options(machine).contains('--close-server');
      expect(review(machine)['Changed'], closes ? 'Its firewall and how one logs in over SSH' : isNull);
      expect(review(machine)['Stays as it is'], closes ? isNull : 'Its SSH settings, its firewall and its name');
    }
    final here = review(adding()..place = MachinePlace.thisLinux);
    expect(here['Stays as it is'], 'Its SSH settings, its firewall and its name');
  });

  // Harm: messages reach the agents unscreened, and nobody was told.
  test('the message filter is left out only where the person took it out, and the page says so', () {
    final machine = adding();
    expect(options(machine), isNot(contains('--without')));
    expect(review(machine)['Left out'], isNull);
    machine.want(WantedPart.filter, wanted: false);
    expect(options(machine), containsAllInOrder(['--without', 'filter', '--unsafe-confirmed']));
    expect(review(machine)['Left out'], contains('unscreened'));
  });

  // Harm: a person agrees to the setup script alone, and more runs as root after it.
  test('what runs after the setup script is said before it starts', () {
    expect(afterTheSetup(adding()..want(WantedPart.gvisor, wanted: true)), isNull);
    final server = adding(system: ubuntu)..peopleTyped = '3';
    expect(
      afterTheSetup(server),
      'After it, as root as well, Porelo sets up: the sharing of its memory among 3 people.',
    );
    server.want(WantedPart.chat, wanted: true);
    expect(afterTheSetup(server), endsWith(': Chat and the sharing of its memory among 3 people.'));
    expect(afterTheSetup(server..peopleTyped = '1'), endsWith('Porelo sets up: Chat.'));
    server.want(WantedPart.chat, wanted: false);
    expect(afterTheSetup(server), 'After it, as root as well, Porelo sets the server up for one person.');
    server.want(WantedPart.chat, wanted: true);
    expect(afterTheSetup(server..use = MachineUse.workedOn), endsWith(': Chat.'));
  });

  test('gVisor and the snapshots reach the script where they are wanted', () {
    final machine = adding()..want(WantedPart.gvisor, wanted: true);
    expect(options(machine, snapshots: true), containsAllInOrder(['--with-gvisor', '--distribution', 'snapshots']));
  });

  // Harm: tasks run as root.
  test('root is never the account for work', () {
    expect(options(adding(), login: 'root').take(2), ['--user', accountForRoot]);
    expect(review(adding(), login: 'root')['Account'], contains(accountForRoot));
    for (final user in ['root', '', '-x', 'a b', 'rowan;echo marker']) {
      expect(
        () => SetupOptions(user: user, agents: const ['porelo-agent-pi']).arguments(),
        throwsA(isA<MachineSetupFailed>()),
        reason: user,
      );
    }
    expect(
      () => const SetupOptions(user: 'rowan', agents: ['--take-off']).arguments(),
      throwsA(isA<MachineSetupFailed>()),
    );
  });

  test('each kind of machine is told in its own words', () {
    final own = review(adding(system: ubuntu)..peopleTyped = '1');
    expect((own['Machine'], own['Its use']), ('build, 203.0.113.10', 'A server for my work with Porelo, for 1 person'));
    expect(own['Installed'], 'Porelo, Pi and the message filter');
    final theirs = review(
      adding(use: MachineUse.organization, system: ubuntu)
        ..organization = const OrganizationHere(name: 'Example Orchard', machines: ['orchard'])
        ..organizationMachine = 'orchard'
        ..peopleTyped = '5',
    );
    expect(theirs['Machine'], 'orchard, 203.0.113.10', reason: 'the name the organization lists it by');
    expect(theirs['Its use'], 'A server for 5 people of Example Orchard');
    expect(theirs['Changed'], 'Its name, its firewall and who may log in over SSH');
    final mac = review(adding()..place = MachinePlace.here);
    expect(mac['Machine'], 'build, a new VM on this Mac with 16 GB of memory');
    expect((mac['Its use'], mac['Stays as it is']), (null, 'Everything on this Mac outside the VM'));
  });
}
