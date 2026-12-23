import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/common.dart' as contract show HostKey;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/forge_names.dart';
import 'package:porelo_frontend/src/app/start_sources.dart';

import '../features/support/world.dart' show FakeBackend;
import '../support/said.dart';

AdapterInstance _serving(String address, String? forgeName) =>
    AdapterInstance(service: 'review', address: address, forgeName: forgeName);

void main() {
  // Harm: a server is shown under a product's name nobody gave it, so a person sends a token to the wrong place.
  test('a forge has the name given for its own address alone', () {
    final names = forgeNamesFrom(
      instances: <AdapterInstance>[
        _serving('https://forge.example.org/', 'Acme Forge'),
        _serving('https://github.com/', null),
      ],
      records: const <CredentialRecord>[
        CredentialRecord(
          instance: CredentialInstance(adapter: 'three', address: 'https://other.example.org:8443/'),
          forgeName: 'Other',
        ),
      ],
    );
    expect(names[forgeNameKey('Forge.example.org')], 'Acme Forge');
    expect(names[forgeNameKey('https://forge.example.org:443')], 'Acme Forge');
    expect(names[forgeNameKey('https://forge.example.org:8443/')], isNull);
    expect(names[forgeNameKey('https://other.example.org:8443')], 'Other');
    expect(names[forgeNameKey('github.com')], isNull);
  });

  // Harm: one adapter's name is shown for what another one reaches.
  test('an address two adapters name differently has no name', () {
    expect(
      forgeNamesFrom(
        instances: <AdapterInstance>[
          _serving('https://forge.example.org/', 'One'),
          _serving('https://forge.example.org/', 'Two'),
        ],
      ),
      isEmpty,
    );
  });

  // Harm: a machine that cannot list its adapters loses the names its credentials still give.
  test('the names are read from what of the machine answers', () async {
    final machine = FakeBackend(const <Task>[])
      ..adaptersAreMissing = true
      ..theRecords = const <CredentialRecord>[
        CredentialRecord(
          instance: CredentialInstance(adapter: 'one', address: 'https://forge.example.org/'),
          forgeName: 'Acme Forge',
        ),
      ];
    final sources = StartSources(machine);
    addTearDown(sources.dispose);
    await sources.readTheForgeNames();
    expect(sources.forgeNames.value, <String, String>{'forge.example.org': 'Acme Forge'});
  });

  // Harm: what the machine did not find out is read as confirmed.
  test('whether a forge publishes a host key is taken over as the machine says it', () {
    bool? read(Map<String, Object?> more) => HostKey.from(
      said(contract.HostKey.fromJson, <String, dynamic>{'type': 'ssh-rsa', 'fingerprint': 'SHA256:a', ...more}),
    ).published;
    expect(read(const {'published': true}), isTrue);
    expect(read(const {'published': false}), isFalse);
    expect(read(const {}), isNull);
  });
}
