import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/connections.dart';
import 'package:porelo_frontend/src/app/device_key.dart';
import 'package:porelo_frontend/src/app/vault.dart';

import '../features/support/world.dart' show FakeBackend;

CredentialRecord _record({
  String id = 'token-github',
  String source = 'VAULT',
  String location = '',
  String address = 'https://github.com/',
  String login = 'me',
}) => CredentialRecord(
  id: id,
  account: CredentialAccount(login: login),
  instance: CredentialInstance(adapter: 'github', address: address),
  holder: CredentialHolder.person,
  kind: 'token',
  source: source,
  location: location,
  present: true,
);

/// A machine that holds [records] and does what it is asked in two calls, each of which can fail.
class _Machine extends FakeBackend {
  _Machine(this.records) : super(const <Task>[]);

  List<CredentialRecord> records;
  bool isOpen = true;
  Object? forgetFails, removeFails;
  Completer<void>? forgetWaits, removeWaits;
  final asked = <String>[];

  @override
  Future<VaultState> credentials() async =>
      VaultState(vault: 'vault.bin', exists: true, credentials: const [], readable: isOpen, records: records);

  @override
  Future<CredentialForgotten> credentialForget(String id) async {
    asked.add('forget $id');
    await forgetWaits?.future;
    if (forgetFails case final failure?) throw failure;
    records = [
      for (final each in records)
        if (each.id != id) each,
    ];
    return const CredentialForgotten(forgotten: true, leftBehind: 'credential/token-github');
  }

  @override
  Future<void> credentialRemove(String name) async {
    asked.add('remove $name');
    await removeWaits?.future;
    if (removeFails case final failure?) throw failure;
  }
}

/// Taking a credential away whole: its record, and its secret where the vault holds it.
void main() {
  late _Machine machine;
  late Connections connections;

  Future<void> holding(CredentialRecord record) async {
    machine = _Machine([record]);
    connections = Connections();
    await connections.lookAt(machine, 'laptop');
  }

  test('a credential of the vault goes with its secret, the record first', () async {
    await holding(_record());
    await connections.remove(machine, _record());
    expect(machine.asked, ['forget token-github', 'remove credential/token-github']);
    expect(connections.removedWords, 'Removed token-github. Its secret is deleted from the vault.');
    expect(connections.left, isNull);
    expect(connections.all, isEmpty);
  });

  // Harm: the record goes and its secret stays in a vault that was locked while the question was open.
  test('a vault locked by the time of the yes loses nothing', () async {
    await holding(_record());
    machine.isOpen = false;
    await connections.remove(machine, _record());
    expect(machine.asked, isEmpty);
    expect(connections.removedWords, startsWith('Nothing was removed. The vault is locked.'));
    expect(connections.removalRefused, isTrue);
  });

  // Harm: the person agreed to remove one credential, and another that took its name is deleted.
  test('a credential that changed while the question was open stays', () async {
    await holding(_record());
    machine.records = [_record(address: 'https://forge.example.org/')];
    await connections.remove(machine, _record());
    expect(machine.asked, isEmpty);
    expect(connections.removedWords, contains('changed on the machine meanwhile'));
  });

  // Harm: the token of another account, declared under the same name meanwhile, is deleted.
  test('a credential that became another account\'s stays', () async {
    await holding(_record());
    machine.records = [_record(login: 'someone-else')];
    await connections.remove(machine, _record());
    expect(machine.asked, isEmpty);
    expect(connections.removedWords, contains('changed on the machine meanwhile'));
  });

  // Harm: the page is read again while the record goes, and its secret stays without a word.
  test('a page read again meanwhile does not keep the secret from going', () async {
    await holding(_record());
    machine.forgetWaits = Completer<void>();
    final removing = connections.remove(machine, _record());
    await pumpEventQueue();
    final reading = connections.lookAt(machine, 'laptop');
    await pumpEventQueue();
    machine.forgetWaits!.complete();
    await Future.wait([removing, reading]);
    expect(machine.asked, ['forget token-github', 'remove credential/token-github']);
    expect(connections.removedWords, 'Removed token-github. Its secret is deleted from the vault.');
    expect(connections.busy, isFalse);
  });

  // Harm: the machine is no longer watched, and another one that took its place loses a credential.
  test('nothing goes once the machine is let go of', () async {
    final held = _Held([_record()]);
    connections = Connections()..prepareFor('laptop');
    final removing = connections.remove(held, _record());
    connections.letGo();
    held.answer.complete();
    await removing;
    expect(held.asked, isEmpty);
  });

  // Harm: the notice of a secret that stayed vanishes with the next removal, and nobody deletes it.
  test('two secrets that stayed are both offered for deleting', () async {
    await holding(_record());
    machine
      ..records = [_record(), _record(id: 'token-other')]
      ..removeFails = const DaemonRefusal('CredentialRefused', {'message': 'Not now.'});
    await connections.remove(machine, _record());
    machine.removeFails = null;
    await connections.remove(machine, _record(id: 'token-other'));
    expect(connections.leftWords, contains('Porelo no longer uses token-github'));
    await connections.removeWhatIsLeft(machine);
    expect(machine.asked.last, 'remove credential/token-github');
    expect(connections.left, isNull);
  });

  for (final (source, location, said) in const [
    ('FILE', '/keys/id', 'The file /keys/id stays.'),
    ('AGENT', '', 'The key stays in the ssh agent.'),
    ('ENVIRONMENT', 'TOKEN', 'The variable TOKEN stays.'),
  ]) {
    // Harm: a person's own file or key is deleted, or is said to be.
    test('only the record of a secret in $source goes, with the vault locked too', () async {
      final record = _record(source: source, location: location);
      await holding(record);
      machine.isOpen = false;
      await connections.remove(machine, record);
      expect(machine.asked, ['forget token-github']);
      expect(connections.removedWords, 'Removed token-github. $said');
    });
  }

  // Harm: a deletion that takes its few seconds reads as one that failed.
  test('a secret on its way out is not said to have stayed', () async {
    await holding(_record());
    machine.removeWaits = Completer<void>();
    final removing = connections.remove(machine, _record());
    await pumpEventQueue();
    expect(machine.asked.last, 'remove credential/token-github');
    expect(connections.busy, isTrue);
    expect(connections.left, isNull);
    machine.removeWaits!.complete();
    await removing;
    expect(connections.removedWords, startsWith('Removed token-github.'));
  });

  // Harm: "removed" is said while the secret still lies in the vault, where nothing lists it.
  test('a secret that did not go is said to be there still, and its deleting is offered again', () async {
    await holding(_record());
    machine.removeFails = const DaemonRefusal('CredentialRefused', {'reason': 'VAULT_LOCKED'});
    await connections.remove(machine, _record());
    expect(connections.removedWords, isEmpty);
    expect(connections.leftWords, contains('its secret still lies in the vault. The vault is locked.'));

    machine
      ..removeFails = null
      ..asked.clear();
    await connections.removeWhatIsLeft(machine);
    expect(machine.asked, ['remove credential/token-github']);
    expect(connections.left, isNull);
    expect(connections.removedWords, startsWith('Removed token-github.'));
  });

  test('a secret the machine no longer has is gone', () async {
    await holding(_record());
    machine.removeFails = const DaemonRefusal('CredentialRefused', {'reason': 'NO_SUCH_CREDENTIAL'});
    await connections.remove(machine, _record());
    expect(connections.left, isNull);
    expect(connections.removedWords, startsWith('Removed token-github.'));
  });

  // Harm: contact is lost after the machine forgot the record, and nobody learns that a secret may be left.
  test('contact lost with the first call says that it is not known what went', () async {
    await holding(_record());
    machine.forgetFails = const Disconnected('the tunnel is down');
    await connections.remove(machine, _record());
    expect(connections.problem, isNotNull);
    expect(connections.leftWords, contains('Whether token-github was removed is not known'));

    // Still recorded: nothing was removed, so nothing is left over.
    await connections.lookAt(machine, 'laptop');
    expect(connections.left, isNull);
  });

  test('a refused first call removes nothing and says what the machine said', () async {
    await holding(_record());
    machine.forgetFails = const DaemonRefusal('CredentialRefused', {'message': 'It is in use by a task.'});
    await connections.remove(machine, _record());
    expect(machine.asked, ['forget token-github']);
    expect(connections.removedWords, 'Nothing was removed. It is in use by a task.');
  });

  group('the vault and the credentials of one page', () {
    late StoreAnswers answers;
    late Vault vault;

    setUp(() {
      answers = StoreAnswers();
      vault = Vault(keys: MemoryDeviceKeyStore())..answers = answers;
      connections = Connections()..answers = answers;
      answers
        ..join(vault, vault.take)
        ..join(connections, connections.take);
      vault.about = 'laptop';
      connections.prepareFor('laptop');
    });

    // Harm: the older of two answers comes last, and a credential just added vanishes or reads as missing.
    test('show the answer to the latest question, whichever comes last', () async {
      final old = _Held(const []), fresh = _Held([_record()]);
      final first = vault.lookAt(old, 'laptop');
      final second = connections.lookAt(fresh, 'laptop');
      fresh.answer.complete();
      await second;
      expect(vault.state!.records, hasLength(1), reason: 'the vault shows what the credentials were answered');
      old.answer.complete();
      await first;
      expect(vault.state!.records, hasLength(1));
      expect(connections.all, hasLength(1));
      expect(vault.busy, isFalse);
    });

    // Harm: the vault is known to be locked, an older answer says open, and the record goes without its secret.
    test('remove nothing on an answer that is no longer the latest', () async {
      final held = _Held([_record()]);
      final removing = connections.remove(held, _record());
      await vault.lookAt(_Machine([_record()])..isOpen = false, 'laptop');
      held.answer.complete();
      await removing;
      expect(held.asked, isEmpty);
      expect(connections.removedWords, startsWith('Nothing was removed.'));
    });

    // Harm: an earlier question fails late, and the page says it was not read over rows that were.
    test('drop the failure of an earlier question once a later one is answered', () async {
      final old = _Held(const []), fresh = _Held([_record()]);
      final first = vault.lookAt(old, 'laptop');
      final second = connections.lookAt(fresh, 'laptop');
      fresh.answer.complete();
      await second;
      old.answer.completeError(const Disconnected('the tunnel is down'));
      await first;
      expect(vault.problem, isNull);
      expect(connections.problem, isNull);
    });
  });

  // Harm: the machine's page and the bar over the entries count the same vault differently.
  test('the entries of a vault are counted once each, those without their value named', () {
    const missing = CredentialRecord(
      id: 'old',
      instance: CredentialInstance(adapter: 'github', address: 'https://github.com/'),
      holder: CredentialHolder.person,
      kind: 'token',
      source: 'VAULT',
      present: false,
    );
    VaultState state({required bool readable}) => VaultState(
      vault: 'vault.bin',
      exists: true,
      readable: readable,
      credentials: const [
        Credential(name: 'my-api', type: 'api-key', characters: 3),
        Credential(name: 'token-github', type: 'token', characters: 3),
      ],
      records: [
        _record(),
        missing,
        _record(source: 'FILE', location: '/keys/id'),
      ],
    );
    expect(vaultEntriesWords(state(readable: true)), '3 entries, 1 missing');
    expect(vaultEntriesWords(state(readable: false)), '3 entries');
  });
}

/// A machine that answers what it holds only when told to.
class _Held extends _Machine {
  _Held(super.records);

  final answer = Completer<void>();

  @override
  Future<VaultState> credentials() async {
    await answer.future;
    return super.credentials();
  }
}
