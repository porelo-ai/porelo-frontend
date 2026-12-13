import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

void main() {
  // Harm: a state a later porelo adds is read as some known state, so the page says something porelo never said.
  test('a feature state this window does not know is refused by its name', () {
    expect(
      () => Installation.from(const {
        'kind': 'local',
        'features': [
          {'name': 'forge', 'state': 'half'},
        ],
      }),
      throwsA(isA<FormatException>().having((ex) => ex.message, 'message', allOf(contains('forge'), contains('half')))),
    );
  });

  // Harm: a stopped run of unknown kind is offered as a stopped install, and installed over a half-done removal.
  test('a partial feature stopped in a run this window does not know is refused', () {
    for (final stopped in ['upgrading', 'Installing']) {
      expect(
        () => Installation.from({
          'kind': 'local',
          'features': [
            {'name': 'forge', 'state': 'partial', 'stopped': stopped},
          ],
        }),
        throwsA(isA<FormatException>()),
        reason: stopped,
      );
    }
  });

  // Harm: a filter package left half installed refuses the whole reply, and no feature of the machine is shown.
  test('a partial feature with no stopped run is read as a package half installed', () {
    final read = Installation.from(const {
      'kind': 'host',
      'features': [
        {'name': 'filter', 'state': 'partial', 'stopped': null},
      ],
    });
    expect(read.features.single.state, FeatureState.partial);
    expect(read.features.single.stopped, isNull);
  });

  // Harm: the window says a step of its own where porelo and the planner say another, or none at all.
  test('a minimal installation is read with porelo\'s step and command, and refused without them', () {
    const step = 'Install the full installation, so this computer can chat and plan.';
    const command = 'sudo /usr/libexec/porelo-host/installation full --person alice';
    final read = Installation.from(const {'kind': 'minimal', 'features': <Object>[], 'step': step, 'command': command});
    expect(read.step, step);
    expect(read.command, command);
    for (final missing in [
      {'step': step},
      {'command': command},
      {'step': ' ', 'command': command},
    ]) {
      expect(
        () => Installation.from({'kind': 'minimal', 'features': <Object>[], ...missing}),
        throwsA(isA<FormatException>()),
        reason: '$missing',
      );
    }
    expect(
      () => Installation.from(const {'kind': 'local', 'features': <Object>[], 'step': step, 'command': command}),
      throwsA(isA<FormatException>()),
    );
  });

  // Harm: the window refuses what porelo really sends, and a minimal machine reads as not readable.
  test('the reply porelo gives for a minimal machine is read whole', () {
    final read = Installation.from(
      jsonDecode(
        '{"kind":"minimal","features":[{"name":"matrix","state":"absent","holders":[]},'
        '{"name":"forge","state":"absent","holders":[]},{"name":"kvm","state":"absent","holders":[]},'
        '{"name":"vm-pool","state":"absent","holders":[]},{"name":"filter","state":"absent","holders":[]}],'
        '"step":"The full installation needs the package porelo-host-collection first, then one step: run its '
        'entry as root for frontend.","command":"sudo /usr/libexec/porelo-host/installation full --person frontend"}',
      ) as Map<String, dynamic>,
    );
    expect(read.kind, InstallationKind.minimal);
    expect(read.features.map((each) => each.name), ['matrix', 'forge', 'kvm', 'vm-pool', 'filter']);
    expect(read.features.every((each) => each.state == FeatureState.absent), isTrue);
    expect(read.step, startsWith('The full installation needs the package porelo-host-collection first'));
    expect(read.command, 'sudo /usr/libexec/porelo-host/installation full --person frontend');
  });

  test('a holder with no process number is said without one', () {
    expect(const FeatureHolder(user: 'bob', comm: 'python3').words, 'python3 (bob), a process: gave no reason');
    expect(const FeatureHolder().words, 'a process, which has ended: its lock was kept by a child');
  });

  test('an installation kind this window does not know is refused, never read as minimal', () {
    expect(() => Installation.from(const {'kind': '', 'features': <Object>[]}), throwsA(isA<FormatException>()));
    expect(
      () => Installation.from(const {'kind': 'laptop', 'features': <Object>[]}),
      throwsA(isA<FormatException>().having((ex) => ex.message, 'message', contains('laptop'))),
    );
  });

  test('the reply is read whole: kind, states, the stopped run, the reason and every holder', () {
    final read = Installation.from(const {
      'kind': 'host',
      'features': [
        {
          'name': 'matrix',
          'state': 'installed',
          'holders': [
            {
              'holder': 'porelod',
              'user': 'alice',
              'pid': 4242,
              'start': 123456789,
              'since': '2026-12-13T08:00:00Z',
              'why': 'polls two conversations',
            },
            {'holder': null, 'user': 'bob', 'pid': 5151, 'start': 1, 'since': null, 'why': null, 'comm': 'python3'},
            {'holder': null, 'user': null, 'pid': 6161, 'start': null, 'since': null, 'why': null, 'comm': null},
          ],
        },
        {'name': 'forge', 'state': 'partial', 'stopped': 'removing'},
        {'name': 'kvm', 'state': 'unread', 'reason': 'kvm.json cannot be read'},
        {'name': 'vm-pool', 'state': 'removing'},
        {'name': 'filter', 'state': 'absent'},
      ],
    });
    expect(read.kind, InstallationKind.host);
    expect(read.features.map((each) => each.state), [
      FeatureState.installed,
      FeatureState.partial,
      FeatureState.unread,
      FeatureState.removing,
      FeatureState.absent,
    ]);
    expect(read.features[1].stopped, 'removing');
    expect(read.features[2].reason, 'kvm.json cannot be read');
    expect(read.features[0].holders.map((each) => each.words), [
      'porelod (alice): polls two conversations',
      'python3 (bob), process 5151: gave no reason',
      'process 6161, which has ended: its lock was kept by a child',
    ]);
  });
}
