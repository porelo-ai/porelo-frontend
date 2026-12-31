import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/add_machine.dart';

void main() {
  List<String> titles(AddMachine adding) => [for (final step in adding.steps) step.title];

  // Harm: a person who is not asked what decides over their machine, or is asked what does not concern it.
  test('each kind of machine has its own steps', () {
    final adding = AddMachine(place: MachinePlace.here);
    expect(titles(adding), ['Where', 'The VM', 'What it gets', 'Check and start', 'Install']);

    adding.place = MachinePlace.thisLinux;
    expect(titles(adding), ['Where', 'The machine', 'What it gets', 'Check and start', 'Install']);

    adding.place = MachinePlace.overSsh;
    expect(titles(adding), ['Where', 'The machine', 'Its use', 'What it gets', 'Check and start', 'Install']);

    adding.use = MachineUse.organization;
    expect(titles(adding), [
      'Where',
      'The machine',
      'Its use',
      'What it gets',
      'Its login',
      'Check and start',
      'Install',
      'Forge token',
    ]);

    adding.runsPorelo = true;
    expect(titles(adding), ['Where', 'The machine']);
  });

  // Harm: a new machine that is only listed, never set up, because another one ran Porelo.
  test('what was found on one machine does not hold for another address or login', () {
    final adding = AddMachine()
      ..address = '203.0.113.10'
      ..login = 'rowan'
      ..runsPorelo = true
      ..address = ' 203.0.113.10 ';
    expect(adding.runsPorelo, isTrue, reason: 'the same address');

    adding.address = '203.0.113.11';
    expect(adding.runsPorelo, isFalse);

    adding
      ..runsPorelo = true
      ..login = 'robin';
    expect(adding.runsPorelo, isFalse);

    adding
      ..runsPorelo = true
      ..place = MachinePlace.thisLinux;
    expect(adding.runsPorelo, isFalse, reason: 'this computer is another machine');
  });

  // Harm: a pasted address that ssh reads as an option and so runs a program on the person's own computer.
  test('nothing ssh could take for an option or a second word is an address or a login', () {
    final adding = AddMachine();
    expect(adding.whyNotWhere, contains('address'));
    adding.login = 'ubuntu';
    for (final refused in ['-oProxyCommand=echo marker', 'rowan@build', 'build test', 'build\nother', r'$(echo)']) {
      adding.address = refused;
      expect(adding.whyNotWhere, contains('address'), reason: refused);
    }
    for (final taken in ['203.0.113.10', '2001:db8::10', 'build.example.test', 'my_build']) {
      adding.address = taken;
      expect(adding.whyNotWhere, isNull, reason: taken);
    }
    for (final refused in ['', '-l', 'ro wan', 'rowan@build', 'rowan;echo']) {
      adding.login = refused;
      expect(adding.whyNotWhere, contains('login'), reason: refused);
    }
  });

  test('a machine on this computer needs no address', () {
    for (final place in [MachinePlace.here, MachinePlace.thisLinux]) {
      expect(AddMachine(place: place).whyNotWhere, isNull, reason: place.name);
    }
  });

  test('a machine another program connects is only added, by the whole path of its socket', () {
    final adding = AddMachine(place: MachinePlace.forwarded);
    expect(titles(adding), ['Where', 'The machine']);
    for (final refused in ['', 'porelod.sock']) {
      adding.socket = refused;
      expect(adding.whyNotWhere, contains('socket'), reason: refused);
    }
    adding.socket = ' /tmp/porelod-remote.sock ';
    expect(adding.whyNotWhere, isNull);
    expect(adding.socket, '/tmp/porelod-remote.sock');
  });

  // Harm: a setup that was left goes on with no socket, and a machine nothing reaches is added.
  test('a socket named is kept for going on', () {
    final left = AddMachine(place: MachinePlace.forwarded)..socket = '/tmp/porelod-remote.sock';
    final adding = AddMachine()..takeKept(left.kept);
    expect((adding.place, adding.socket), (MachinePlace.forwarded, '/tmp/porelod-remote.sock'));
  });

  // Harm: on a disk that does not tell capitals apart, two machines share one socket, and the second never connects.
  test('a name that differs from a taken one only in capitals is taken', () {
    final adding = AddMachine(taken: const ['Porelo'])..name = 'porelo';
    expect(adding.whyNotName, 'A machine called Porelo is on the list already.');
  });

  // Harm: a machine is given the name this computer's own entry has, and is then not added at all.
  test('the name of this computer without Porelo is free for this computer alone', () {
    final adding = AddMachine(withoutPorelo: const ['this machine'])..name = 'this-machine';
    for (final place in MachinePlace.values) {
      adding.place = place;
      final here = place == MachinePlace.here || place == MachinePlace.thisLinux;
      expect(adding.whyNotName, here ? isNull : contains('on the list already'), reason: place.name);
    }
  });

  // Harm: a new machine takes the name of a saved host that cannot be read, and the two are told apart by nothing.
  test('the name of a saved machine that cannot be read is taken, on every way', () {
    const words = 'A saved machine called build cannot be read. Choose another name.';
    for (final place in MachinePlace.values) {
      final adding = AddMachine(place: place, taken: const ['vm'], setAside: const ['build'])..name = 'build';
      expect(adding.whyNotName, words, reason: place.name);
      adding.name = 'Build';
      expect(adding.whyNotName, words, reason: 'other capitals, ${place.name}');
      adding.name = 'vm';
      expect(adding.whyNotName, 'A machine called vm is on the list already.');
      adding.name = 'build-2';
      expect(adding.whyNotName, isNull);
    }
    final both = AddMachine(withoutPorelo: const ['build'], setAside: const ['build'])..name = 'build';
    expect(both.whyNotName, 'A machine called build is on the list already.');
  });

  // Harm: the wizard proposes a name it then refuses.
  test('the name proposed is none of a saved machine that cannot be read', () {
    expect(AddMachine(taken: const ['Porelo 2'], setAside: const ['porelo']).name, 'Porelo 3');
  });
}
