import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/credential_instances.dart';

void main() {
  const forgejo = CredentialInstance(adapter: 'forgejo', address: 'https://forge.example.org/');
  const github = CredentialInstance(adapter: 'github', address: 'https://forge.example.org/');
  final name = '--id=${credentialIdFor(forgejo, prefix: 'token')}';

  CredentialRecord token(CredentialInstance instance, {CredentialException? only}) => CredentialRecord(
    id: credentialIdFor(instance, prefix: 'token'),
    instance: instance,
    holder: CredentialHolder.person,
    exception: only,
    kind: 'token',
    source: 'VAULT',
    protected: true,
    present: true,
  );

  // Harm: a renewed token stands beside the old one, and Porelo can use neither, as both serve the same forge.
  test('a token typed again replaces the one of the same instance', () {
    expect(storeTokenCommand(forgejo, records: [token(forgejo)]), contains(name));
  });

  // Harm: the token of another adapter at the same host is overwritten.
  test('a token never takes the name of another instance', () {
    expect(storeTokenCommand(forgejo, records: [token(github)]), isNot(contains(name)));
  });

  // Harm: a token kept for one service alone is overwritten by the one typed for the whole forge.
  test('a token never takes the name of one that serves a single service', () {
    final registry = token(forgejo, only: const CredentialException(service: 'registry'));
    expect(storeTokenCommand(forgejo, records: [registry]), isNot(contains(name)));
  });
}
