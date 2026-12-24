import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_files.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/hand_in.dart';

import '../support/said.dart';

HandedFile _file([String? from]) => HandedFile.from(
  said(contract.HandedFile.fromJson, {
    'name': 'logo.png',
    'bytes': 120,
    'sha256': 'ab' * 32,
    'at': '',
    'by': 'somebody',
    'run': '',
    'from': ?from,
  }),
);

void main() {
  // Harm: what an agent had fetched from anywhere reads as given by the person, who then trusts it.
  test('a fetched file names its address, and one handed in its account', () {
    expect(handedInHow(_file('https://forge.example/a/logo.png')), 'fetched from https://forge.example/a/logo.png');
    expect(handedInHow(_file()), 'by somebody');
  });

  // Harm: an address that carries a token is shown, or its refusal turns the file into the person's.
  test('a secret in the address is never shown, and an unreadable address is still not the person', () {
    expect(handedInHow(_file('https://u:pw@forge.example/a?token=t#f')), 'fetched from https://forge.example/a');
    for (final from in ['https://a b/', '/a?token=t', '//u:pw@forge.example/a', 'http://forge.example/a', '']) {
      expect(handedInHow(_file(from)), 'fetched from (address not shown)', reason: from);
    }
  });

  // Harm: a fetched file a person took back reads as if it had come from that person.
  test('the record names who took a fetched file back and where it came from', () {
    final record = HandInRecord()
      ..task = 'work'
      ..record = [
        for (final event in ['given', 'replaced', 'taken back'])
          HandInEvent(event: event, file: _file('https://forge.example/a')),
        HandInEvent(event: 'given', file: _file()),
      ];
    addTearDown(record.dispose);
    expect(record.lines('work'), [
      'logo.png given, fetched from https://forge.example/a',
      'logo.png replaced, fetched from https://forge.example/a',
      'logo.png taken back by somebody, fetched from https://forge.example/a',
      'logo.png given by somebody',
    ]);
  });
}
