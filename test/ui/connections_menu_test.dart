import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/connections.dart';
import 'package:porelo_frontend/src/client/models.dart';

import '../support/credentials_page.dart';

/// Connections whose reading the test turns on and off, as a read or a change does.
class _Turning extends Connections {
  void turn({required bool busy}) {
    this.busy = busy;
    notifyListeners();
  }
}

const _key = CredentialRecord(
  id: 'key-github',
  instance: CredentialInstance(adapter: 'git', address: 'ssh://github.com/'),
  holder: CredentialHolder.person,
  kind: 'ssh-key',
  source: 'VAULT',
  protected: true,
  present: true,
);

_Turning _holding(List<CredentialRecord> rows, {bool busy = false, bool vaultOpen = true}) => _Turning()
  ..machine = 'laptop'
  ..read = true
  ..vaultOpen = vaultOpen
  ..busy = busy
  ..all = rows;

/// Adding stands in the view and removing in the menu of its row, offered only while they can be done.
void main() {
  bool removeOffered(WidgetTester tester) =>
      tester.widget<MenuItemButton>(find.byKey(const ValueKey('remove-credential key-github')).last).enabled;

  Future<(bool, bool)> offered(WidgetTester tester, {bool busy = false, bool open = true}) async {
    await showCredentials(
      tester,
      connections: _holding(const [_key], busy: busy, vaultOpen: open),
      vault: vaultOf(open: open, records: const [_key]),
    );
    final add = tester.widget<ButtonStyleButton>(find.byKey(const Key('add-connection'))).enabled;
    await tapOn(tester, 'acts key-github');
    return (add, removeOffered(tester));
  }

  testWidgets('both are offered while the credentials stand still and are answered', (tester) async {
    expect(await offered(tester), (true, true));
  });

  // Harm: a second change starts while the first one still runs, and the two answers cross.
  testWidgets('neither is offered while the credentials are read or changed', (tester) async {
    expect(await offered(tester, busy: true), (false, false));
  });

  // Harm: a credential is removed from a list the machine no longer answers for.
  testWidgets('a row cannot be acted on while the rows are only the ones last read', (tester) async {
    await showCredentials(
      tester,
      connections: _holding(const [_key]),
      vault: vaultOf(records: const [_key]),
      stale: true,
    );
    await tester.tap(find.byKey(const ValueKey('acts key-github')), warnIfMissed: false);
    await pumpOpen(tester);
    expect(find.text('Remove…'), findsNothing);
  });

  // Harm: the record goes and its secret stays in a vault nobody could write to.
  testWidgets('removing a credential of a locked vault is not offered, and says why', (tester) async {
    expect(await offered(tester, open: false), (true, false));
    expect(find.textContaining('Open it first, so that the secret goes too.'), findsWidgets);
  });

  // Harm: a key's re-read ends while the menu is open, and its grey entry does nothing when chosen.
  testWidgets('an entry greyed out when the menu opened turns runnable once the reading ends', (tester) async {
    final connections = _holding(const [_key], busy: true);
    final asked = await showCredentials(
      tester,
      connections: connections,
      vault: vaultOf(records: const [_key]),
    );
    await tapOn(tester, 'acts key-github');
    expect(removeOffered(tester), isFalse);
    connections.turn(busy: false);
    await pumpOpen(tester);
    expect(removeOffered(tester), isTrue, reason: 'the open menu follows the connections');
    await tapOn(tester, 'remove-credential key-github');
    await tapOn(tester, 'remove-confirm');
    expect(asked.removed, ['key-github']);
  });

  // Harm: a second change starts from a menu opened before the first one began.
  testWidgets('an entry runnable when the menu opened is greyed out once a change begins', (tester) async {
    final connections = _holding(const [_key]);
    final asked = await showCredentials(
      tester,
      connections: connections,
      vault: vaultOf(records: const [_key]),
    );
    await tapOn(tester, 'acts key-github');
    expect(removeOffered(tester), isTrue);
    connections.turn(busy: true);
    await pumpOpen(tester);
    expect(removeOffered(tester), isFalse, reason: 'the open menu follows the connections');
    expect(asked.removed, isEmpty);
  });

  // Harm: a yes to a question that stood while another change began starts a second one across it.
  testWidgets('a yes given while another change runs removes nothing', (tester) async {
    final connections = _holding(const [_key]);
    final asked = await showCredentials(
      tester,
      connections: connections,
      vault: vaultOf(records: const [_key]),
    );
    await tapOn(tester, 'acts key-github');
    await tapOn(tester, 'remove-credential key-github');
    connections.turn(busy: true);
    await tester.pump();
    await tapOn(tester, 'remove-confirm');
    expect(asked.removed, isEmpty);
  });

  // Harm: a person deletes a secret that cannot be had back, or takes a file for deleted that stays.
  for (final (source, location, says) in [
    ('VAULT', '', 'its secret is deleted from the vault. This cannot be undone.'),
    ('FILE', '/home/ada/key', 'Porelo can then no longer use it. The file /home/ada/key stays.'),
    ('AGENT', 'SHA256:abc', 'Porelo can then no longer use it. The key stays in the ssh agent.'),
    ('ENVIRONMENT', 'FORGE_TOKEN', 'Porelo can then no longer use it. The variable FORGE_TOKEN stays.'),
  ]) {
    testWidgets('the question says what removing does to a secret in $source, and a no removes nothing', (
      tester,
    ) async {
      final record = CredentialRecord(
        id: 'the-one',
        instance: _key.instance,
        kind: 'ssh-key',
        source: source,
        location: location,
        present: true,
      );
      final asked = await showCredentials(
        tester,
        connections: _holding([record]),
        vault: vaultOf(records: [record]),
      );
      await tapOn(tester, 'acts the-one');
      await tapOn(tester, 'remove-credential the-one');
      expect(find.text('Remove the-one?'), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(const Key('remove-says'))).data, contains(says));
      await tapOn(tester, 'remove-keep');
      expect(asked.removed, isEmpty);
    });
  }

  // Harm: a row names only an address, and two credentials of one instance cannot be told apart or removed singly.
  testWidgets('an opened row shows the address, the services, whose it is and the account', (tester) async {
    const record = CredentialRecord(
      id: 'review-token',
      instance: CredentialInstance(adapter: 'github', address: 'https://github.com/', path: 'acme/'),
      exception: CredentialException(service: 'review', functions: <String>['comment', 'open']),
      holder: CredentialHolder(kind: 'HOST'),
      account: CredentialAccount(id: '7', login: 'ada'),
      kind: 'token',
      source: 'VAULT',
      protected: true,
      present: true,
      confirmed: true,
    );
    await showCredentials(
      tester,
      connections: _holding(const [record]),
      vault: vaultOf(records: const [record]),
    );
    await tapOn(tester, 'open review-token');
    for (final words in ['review-token', 'https://github.com/acme/ (github)', 'comment, open', 'the host']) {
      expect(find.textContaining(words), findsWidgets, reason: words);
    }
    expect(find.textContaining('not confirmed'), findsNothing);
  });

  // Harm: an account the system never confirmed reads as one it did.
  testWidgets('an account the system did not confirm says so, and none is said as none', (tester) async {
    const unconfirmed = CredentialRecord(
      id: 'token-gitlab',
      instance: CredentialInstance(adapter: 'git', address: 'https://gitlab.example/'),
      account: CredentialAccount(login: 'ada'),
      kind: 'token',
      source: 'VAULT',
      protected: true,
      present: true,
    );
    await showCredentials(
      tester,
      connections: _holding(const [_key, unconfirmed]),
      vault: vaultOf(records: const [_key, unconfirmed]),
    );
    await tapOn(tester, 'open token-gitlab');
    expect(find.textContaining('ada, not confirmed'), findsOneWidget);
    await tapOn(tester, 'open key-github');
    expect(find.textContaining('no account'), findsOneWidget);
  });

  // Harm: a sign-in the machine renews by itself is marked as ended, and a person signs in again for nothing.
  testWidgets('a sign-in renewed with its next use has no mark, and one that is not renewed has', (tester) async {
    CredentialRecord signIn(String id, Map<String, String> parameters) => CredentialRecord(
      id: id,
      instance: const CredentialInstance(adapter: 'provider-a', address: 'https://auth.example.test/'),
      kind: 'oauth',
      parameters: parameters,
      source: 'VAULT',
      protected: true,
      present: true,
      expires: '2020-01-02T03:04:05Z',
    );
    final rows = [
      signIn('renewed', const {'tokenUrl': 'https://auth.example.test/token', 'clientId': 'window'}),
      signIn('imported', const {'tokenUrl': 'https://auth.example.test/token'}),
    ];
    await showCredentials(
      tester,
      connections: _holding(rows),
      vault: vaultOf(records: rows),
    );
    expect(find.text('ended 2020-01-02'), findsOneWidget);
    await tapOn(tester, 'open renewed');
    expect(find.textContaining('renewed when it is used'), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(const ValueKey('credential-row renewed')), matching: find.textContaining('ended')),
      findsNothing,
    );
  });

  // Harm: a machine's locked vault reads as having lost every secret in it.
  testWidgets('a locked vault marks nothing as missing, and an open one marks what is not there', (tester) async {
    const gone = CredentialRecord(id: 'gone', kind: 'token', source: 'VAULT', protected: true);
    await showCredentials(
      tester,
      connections: _holding(const [gone], vaultOpen: false),
      vault: vaultOf(open: false, records: const [gone]),
    );
    expect(find.text('missing'), findsNothing);
    await showCredentials(
      tester,
      connections: _holding(const [gone]),
      vault: vaultOf(records: const [gone]),
    );
    expect(find.text('missing'), findsOneWidget);
    expect(find.textContaining('1 entry, 1 missing'), findsOneWidget);
  });

  // Harm: a vault's entry is hidden behind a credential of the same name that lies in a file.
  testWidgets('an entry and a credential outside the vault of the same name are both listed', (tester) async {
    const outside = CredentialRecord(id: 'same', kind: 'token', source: 'FILE', location: '/f', present: true);
    await showCredentials(
      tester,
      connections: _holding(const [outside]),
      vault: vaultOf(
        records: const [outside],
        entries: const [Credential(name: 'same', type: 'api-key', characters: 3)],
      ),
    );
    expect(find.byKey(const ValueKey('credential-row same')), findsNWidgets(2));
  });

  // Harm: on a phone a name, a mark or an action is cut off or pushed out of the page.
  for (final width in [390.0, 1280.0]) {
    testWidgets('a long name and its actions stay whole at $width', (tester) async {
      const long = CredentialRecord(
        id: 'a-credential-with-a-name-as-long-as-the-machine-allows-it-to-be',
        instance: CredentialInstance(adapter: 'git', address: 'https://a-forge-with-a-long-name.example.org/'),
        kind: 'token',
        source: 'VAULT',
        protected: true,
      );
      await showCredentials(
        tester,
        connections: _holding(const [long]),
        vault: vaultOf(records: const [long]),
        width: width,
      );
      await tapOn(tester, 'open ${long.id}');
      await tapOn(tester, 'acts ${long.id}');
      expect(find.text('Remove…'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
