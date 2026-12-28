import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/hidden_values.dart';

void main() {
  const key = 'AAAAC3NzaC1lZDI1NTE5AAAAIB0000000000000000000000000000000000000000000';

  String hidden(String text, {List<String> addresses = const ['203.0.113.10']}) =>
      (HiddenValues()
            ..keep(addresses)
            ..gather())
          .without(text);

  test('an address is found wherever it stands on its own', () {
    expect(hidden('ssh root@203.0.113.10'), 'ssh root@(hidden)');
    expect(hidden('[203.0.113.10]:2222, 203.0.113.10.'), '[(hidden)]:2222, (hidden).');
    expect(hidden('to Build.Example.org', addresses: ['build.example.org']), 'to (hidden)');
  });

  test('another address and a longer word stay', () {
    expect(hidden('203.0.113.101 and 1203.0.113.10'), '203.0.113.101 and 1203.0.113.10');
    expect(hidden('the latest', addresses: ['test']), 'the latest');
  });

  test('the host is taken out of what a person gives ssh', () {
    expect(hidden('connect to host 203.0.113.10 port 22', addresses: ['root@203.0.113.10']), contains('(hidden)'));
    expect(hidden('at 203.0.113.10', addresses: ['203.0.113.10:2222']), 'at (hidden)');
    expect(hidden('at 2001:db8::1', addresses: ['[2001:db8::1]:22']), 'at (hidden)');
    expect(hidden('at 2001:db8::1', addresses: ['2001:db8::1']), 'at (hidden)');
  });

  test('an address cut short is hidden as far as it goes', () {
    expect(hidden('it said 203.0.1…'), 'it said (hidden)…');
    expect(hidden('and so on…'), 'and so on…');
  });

  test('keys and fingerprints are hidden by how they are written, whoever they belong to', () {
    expect(hidden('ssh-ed25519 $key me', addresses: const []), 'ssh-ed25519 (hidden) me');
    expect(hidden('SHA256:sUa9p5A8FcBf/eTW6wr0v8yI4vfWz2v1HeZ6X7xaiPc', addresses: const []), 'SHA256:(hidden)');
    expect(
      hidden(
        '256 SHA256:sUa9p5A8 |1|UIJnx8qCNURKBG/gcF0tlzdTJ6M=|bXRkCWn5Ph7tJ00mwg9HQpscy/U= (ED25519)',
        addresses: const [],
      ),
      '256 SHA256:(hidden) (hidden) (ED25519)',
    );
    expect(hidden('/porelo-person-6OFA3dlgJZgwOgbZ.pub', addresses: const []), '/porelo-person-(hidden).pub');
    expect(hidden('MD5:aa:bb:cc:dd:ee:ff:00:11', addresses: const []), 'MD5:(hidden)');
  });

  test('fewer than four characters are looked for nowhere', () {
    expect(hidden('page 1 of 10', addresses: ['1', '10']), 'page 1 of 10');
  });

  test('a source counts while it is followed, and what was kept for good', () {
    final values = HiddenValues()..keep(['198.51.100.7']);
    final letGo = values.follow(() => ['203.0.113.10']);
    values.gather();
    expect(values.without('203.0.113.10 198.51.100.7'), '(hidden) (hidden)');
    letGo();
    values.gather();
    expect(values.without('203.0.113.10 198.51.100.7'), '203.0.113.10 (hidden)');
  });

  // Harm: a notification names half of a server whose name holds what looks like a key.
  test('what overlaps is hidden as one', () {
    final values = HiddenValues()
      ..keep(['porelo-person-example123.example.net'])
      ..gather();
    expect(values.without('to porelo-person-example123.example.net now'), 'to (hidden) now');
  });
}
