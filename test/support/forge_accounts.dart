import 'package:porelo_frontend/client.dart';

/// The person's token for the forge at [address], in a machine's vault, as its credentials are listed; [forgeName] is
/// what Porelo calls the forge, where it says so.
CredentialRecord accountAt(String address, {String id = 'mine', String? forgeName}) => CredentialRecord(
  id: id,
  instance: CredentialInstance(adapter: 'github', address: address),
  holder: CredentialHolder.person,
  kind: 'token',
  source: 'VAULT',
  present: true,
  forgeName: forgeName,
);

/// The repository [name] a machine reaches at the forge on [host], as its adapter lists it.
ReachedRepository reachedAt(String host, String name, {bool? push = true}) => ReachedRepository(
  instance: 'https://$host/',
  adapter: 'github',
  fullName: name,
  https: 'https://$host/$name.git',
  ssh: 'git@$host:$name.git',
  defaultBranch: 'main',
  private: true,
  push: push,
);
