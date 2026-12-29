import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/found_machine.dart';

void main() {
  // The contract's own example.
  const example =
      '{"v":1,"system":{"id":"debian","version":"13","name":"Debian GNU/Linux 13","processor":"x86_64"},'
      '"supported":true,"systemd":true,"processors":8,"memory":16777216000,"freeDisk":120000000000,'
      '"porelo":{"version":"0.5.2"},"accounts":[{"name":"agents","vault":true}]}\n';

  FoundMachine found(Map<String, Object?> changes, {Set<String> without = const {}, String login = 'agents'}) {
    final document = (jsonDecode(example) as Map<String, Object?>)
      ..addAll(changes)
      ..removeWhere((key, _) => without.contains(key));
    return FoundMachine.read(jsonEncode(document), login: login);
  }

  List<String> words(FoundMachine machine) => [for (final line in machine.poreloLines) line.words];

  test('the example of the contract is read whole', () {
    final machine = FoundMachine.read(example, login: 'agents');
    expect(machine.machineWords, 'Debian GNU/Linux 13, 8 processors, 16 GB of memory, 120 GB free');
    expect(machine.standing, FoundStanding.runs);
    expect(words(machine), ['Porelo is installed and runs for the account agents', 'Its vault is set up']);
  });

  // Harm: Porelo installed over one that runs, since what could not be read was taken for "none".
  test('what could not be read is said, and never lets anything be installed', () {
    final unread = found({}, without: {'accounts'});
    expect(unread.standing, FoundStanding.notKnown);
    expect(unread.poreloLines.single.fits, isNull);
    final vault = found({
      'accounts': [
        {'name': 'agents'},
      ],
    });
    expect(vault.standing, FoundStanding.runs);
    expect(vault.poreloLines.last, (fits: null, words: 'Whether its vault is set up could not be read'));
    expect(found({}, without: {'processors', 'memory', 'freeDisk'}).machineWords, 'Debian GNU/Linux 13');
  });

  test('a Porelo of others is named, and the account can still be set up', () {
    final machine = found({}, login: 'rowan');
    expect(machine.standing, FoundStanding.installable);
    expect(words(machine), ['Porelo is installed and runs for agents, not for rowan yet']);
    expect(words(found({'accounts': <Object?>[]})), ['Porelo is installed, and runs for no account yet']);
  });

  test('a machine without a Porelo is installable only where its system and systemd allow it', () {
    const none = {'porelo', 'accounts'};
    expect(found({}, without: none).standing, FoundStanding.installable);
    expect(words(found({}, without: none)), ['No Porelo was found there yet']);
    expect(found({'supported': false}, without: none).standing, FoundStanding.unsupported);
    expect(found({'systemd': false}, without: none).standing, FoundStanding.noSystemd);
  });

  // Harm: a login banner, a later form or a cut answer taken for a machine that may be changed.
  test('anything but one answer of the known form is refused with a reason', () {
    for (final other in [
      '',
      'Welcome\n$example',
      '$example$example',
      example.substring(0, 80),
      example.replaceFirst('"v":1', '"v":2'),
      example.replaceFirst('"supported":true,', ''),
      '[]',
    ]) {
      expect(
        () => FoundMachine.read(other, login: 'agents'),
        throwsA(isA<FormatException>().having((e) => e.message, 'message', contains('nothing was installed'))),
        reason: other,
      );
    }
  });
}
