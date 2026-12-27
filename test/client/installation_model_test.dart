import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/machine.dart' as contract;
import 'package:porelo_contracts_wire/wire.dart' show BrokenAnswer;
import 'package:porelo_frontend/client.dart';

import '../support/said.dart';

void main() {
  // Harm: a state a later porelo adds is read as some known state, so the page says something porelo never said.
  test('a feature state this window does not know is refused by its name', () {
    expect(
      () => Installation.from(
        said(contract.InstallationAnswer.fromJson, const {
          'kind': 'local',
          'features': [
            {'name': 'forge', 'state': 'half', 'before': false, 'missing': <String>[]},
          ],
        }),
      ),
      throwsA(isA<FormatException>().having((ex) => ex.message, 'message', allOf(contains('forge'), contains('half')))),
    );
  });

  // Harm: a stopped run of unknown kind is offered as a stopped install, and installed over a half-done removal.
  test('a partial feature stopped in a run this window does not know is refused', () {
    for (final stopped in ['upgrading', 'Installing']) {
      expect(
        () => Installation.from(
          said(contract.InstallationAnswer.fromJson, {
            'kind': 'local',
            'features': [
              {'name': 'forge', 'state': 'partial', 'before': false, 'missing': <String>[], 'stopped': stopped},
            ],
          }),
        ),
        throwsA(isA<FormatException>()),
        reason: stopped,
      );
    }
  });

  // Harm: a filter package left half installed refuses the whole reply, and no feature of the machine is shown.
  test('a partial feature with no stopped run is read as one Porelo set nothing up in', () {
    final read = Installation.from(
      said(contract.InstallationAnswer.fromJson, const {
        'kind': 'host',
        'features': [
          {'name': 'filter', 'state': 'partial', 'before': false, 'missing': <String>[], 'stopped': null},
        ],
      }),
    );
    expect(read.features.single.state, FeatureState.partial);
    expect(read.features.single.stopped, isNull);
  });

  // Harm: a feature that stood before Porelo is offered to be taken out, since nothing said whose it is.
  test('a feature without before or missing is refused', () {
    for (final fields in [
      {'before': false},
      {'missing': <String>[]},
      {'before': 'no', 'missing': <String>[]},
      {
        'before': false,
        'missing': [1],
      },
    ]) {
      expect(
        () => contract.InstallationAnswer.fromJson({
          'kind': 'minimal',
          'features': [
            {'name': 'kvm', 'state': 'installed', 'holders': <Object>[], ...fields},
          ],
        }),
        throwsA(isA<BrokenAnswer>().having((broken) => broken.place, 'place', startsWith('features[0]'))),
        reason: '$fields',
      );
    }
  });

  // Harm: the window refuses what porelo really sends, and a minimal machine reads as not readable.
  test('the reply porelo gives for a minimal machine is read whole', () {
    final read = Installation.from(
      said(
        contract.InstallationAnswer.fromJson,
        jsonDecode(
          '{"kind":"minimal","features":[{"name":"matrix","state":"partial","before":false,'
          '"missing":["its gate","the group porelo-matrix"],"holders":[]},'
          '{"name":"forge","state":"absent","before":false,"missing":[],"holders":[]},'
          '{"name":"kvm","state":"installed","before":true,"missing":[],"holders":[]},'
          '{"name":"vm-pool","state":"absent","before":false,"missing":[],"holders":[]},'
          '{"name":"filter","state":"installed","before":false,"missing":[],"holders":[]}]}',
        ) as Map<String, dynamic>,
      ),
    );
    expect(read.kind, InstallationKind.minimal);
    expect(read.features.map((each) => each.name), ['matrix', 'forge', 'kvm', 'vm-pool', 'filter']);
    expect(read.features.first.missing, ['its gate', 'the group porelo-matrix']);
    expect(read.features.where((each) => each.before).map((each) => each.name), ['kvm']);
  });

  test('a holder with no process number is said without one', () {
    expect(const FeatureHolder(user: 'bob', comm: 'python3').words, 'In use by python3, account bob');
    expect(const FeatureHolder().words, 'In use by a program that is not named');
  });

  test('an installation kind this window does not know is refused, never read as minimal', () {
    expect(
      () => Installation.from(said(contract.InstallationAnswer.fromJson, const {'kind': '', 'features': <Object>[]})),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => Installation.from(
        said(contract.InstallationAnswer.fromJson, const {'kind': 'laptop', 'features': <Object>[]}),
      ),
      throwsA(isA<FormatException>().having((ex) => ex.message, 'message', contains('laptop'))),
    );
  });

  test('the reply is read whole: kind, states, the stopped run, the reason and every holder', () {
    final read = Installation.from(
      said(contract.InstallationAnswer.fromJson, const {
        'kind': 'host',
        'features': [
          {
            'name': 'matrix',
            'state': 'installed',
            'before': false,
            'missing': <String>[],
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
          {'name': 'forge', 'state': 'partial', 'before': false, 'missing': <String>[], 'stopped': 'removing'},
          {
            'name': 'kvm',
            'state': 'unread',
            'before': false,
            'missing': <String>[],
            'reason': 'kvm.json cannot be read',
          },
          {'name': 'vm-pool', 'state': 'removing', 'before': false, 'missing': <String>[]},
          {'name': 'filter', 'state': 'absent', 'before': false, 'missing': <String>[]},
        ],
      }),
    );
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
      'In use by porelod, account alice (process 4242): polls two conversations',
      'In use by python3, account bob (process 5151)',
      'In use by a program that process 6161 started before it ended',
    ]);
  });
}
