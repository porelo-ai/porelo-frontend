import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/connections.dart';
import 'package:porelo_frontend/src/client/models.dart';
import 'package:porelo_frontend/src/ui/connections_view.dart';

/// Connections whose reading the test turns on and off, as a read or a change does.
class _Turning extends Connections {
  void turn({required bool busy}) {
    this.busy = busy;
    notifyListeners();
  }
}

/// Adding and forgetting a credential stand in the view's menu, offered only while they can be done.
const _key = CredentialRecord(
  id: 'key-github',
  instance: CredentialInstance(adapter: 'git', address: 'ssh://github.com/'),
  holder: CredentialHolder.person,
  kind: 'ssh-key',
  source: 'VAULT',
  protected: true,
  present: true,
);

void main() {
  Future<Map<String, bool>> offered(WidgetTester tester, {bool busy = false, bool stale = false}) async {
    final connections = Connections()
      ..machine = 'laptop'
      ..read = true
      ..busy = busy
      ..all = const [_key];
    final filter = TextEditingController();
    addTearDown(filter.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ConnectionsView(
            connections: connections,
            onAdd: () {},
            onForget: (_) {},
            head: (
              id: 'connections laptop',
              path: const [],
              pathKey: const Key('path'),
              notices: const [],
              stale: stale,
              filter: filter,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('connections-menu')));
    // A busy view draws a running bar, so the menu is pumped open, not settled.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    return {
      for (final item in tester.widgetList<MenuItemButton>(find.byType(MenuItemButton)))
        (item.key! as ValueKey<String>).value: item.enabled,
    };
  }

  testWidgets('both are offered while the credentials stand still and are answered', (tester) async {
    expect(await offered(tester), {'add-connection': true, 'forget key-github': true});
  });

  // Harm: a second change starts while the first one still runs, and the two answers cross.
  testWidgets('neither is offered while the credentials are read or changed', (tester) async {
    expect(await offered(tester, busy: true), {'add-connection': false, 'forget key-github': false});
  });

  // Harm: a connection is forgotten from a list the machine no longer answers for.
  testWidgets('forgetting is not offered while the rows are only the ones last read', (tester) async {
    expect(await offered(tester, stale: true), {'add-connection': true, 'forget key-github': false});
  });

  // An open menu follows the view: what it offered when it opened is not what it offers now.
  Future<(_Turning, List<String>)> openWhile(WidgetTester tester, {required bool busy}) async {
    final connections = _Turning()
      ..machine = 'laptop'
      ..read = true
      ..busy = busy
      ..all = const [_key];
    final filter = TextEditingController();
    addTearDown(filter.dispose);
    final forgotten = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ConnectionsView(
            connections: connections,
            onAdd: () {},
            onForget: forgotten.add,
            head: (
              id: 'connections laptop',
              path: const [],
              pathKey: const Key('path'),
              notices: const [],
              stale: false,
              filter: filter,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('connections-menu')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    return (connections, forgotten);
  }

  bool forgetOffered(WidgetTester tester) => tester.widget<MenuItemButton>(find.byType(MenuItemButton).last).enabled;

  // Harm: a key's re-read ends while the menu is open, and its grey Forget does nothing when chosen.
  testWidgets('an entry greyed out when the menu opened turns runnable once the reading ends', (tester) async {
    final (connections, forgotten) = await openWhile(tester, busy: true);
    expect(forgetOffered(tester), isFalse);
    connections.turn(busy: false);
    await tester.pump();
    await tester.pump();
    expect(forgetOffered(tester), isTrue, reason: 'the open menu follows the connections');
    await tester.tap(find.textContaining('Forget key-github'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(forgotten, ['key-github'], reason: 'the id is sent, not an address');
  });

  // Harm: a second change starts from a menu opened before the first one began.
  testWidgets('an entry runnable when the menu opened is greyed out once a change begins', (tester) async {
    final (connections, forgotten) = await openWhile(tester, busy: false);
    expect(forgetOffered(tester), isTrue);
    connections.turn(busy: true);
    await tester.pump();
    await tester.pump();
    expect(forgetOffered(tester), isFalse, reason: 'the open menu follows the connections');
    expect(find.textContaining('Unavailable: Still reading or changing the credentials.'), findsWidgets);
    await tester.tap(find.textContaining('Forget key-github'), warnIfMissed: false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(forgotten, isEmpty);
  });

  /// The view over [rows], read, and the ids it was asked to forget.
  Future<List<String>> show(WidgetTester tester, List<CredentialRecord> rows, {bool vaultOpen = true}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final connections = Connections()
      ..machine = 'laptop'
      ..read = true
      ..vaultOpen = vaultOpen
      ..all = rows;
    final filter = TextEditingController();
    addTearDown(filter.dispose);
    final forgotten = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ConnectionsView(
            connections: connections,
            onAdd: () {},
            onForget: forgotten.add,
            head: (
              id: 'connections laptop',
              path: const [],
              pathKey: const Key('path'),
              notices: const [],
              stale: false,
              filter: filter,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    return forgotten;
  }

  String said(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(ValueKey<String>(key))).data!;

  // Harm: a row names only an address, and two credentials of one instance cannot be told apart or forgotten singly.
  testWidgets('a row shows the id, the instance, the services, whose it is and the account', (tester) async {
    await show(tester, const [
      CredentialRecord(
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
      ),
    ]);

    expect(find.text('review-token'), findsOneWidget);
    expect(said(tester, 'instance review-token'), 'https://github.com/acme/ (github), review: comment, open');
    expect(said(tester, 'described review-token'), startsWith('a token of the host, ada, confirmed, in the vault'));
    expect(find.byKey(const ValueKey<String>('unconfirmed review-token')), findsNothing);
  });

  // Harm: an account the system never confirmed reads as one it did.
  testWidgets('an account the system did not confirm says so', (tester) async {
    await show(tester, const [
      CredentialRecord(
        id: 'token-gitlab',
        instance: CredentialInstance(adapter: 'git', address: 'https://gitlab.example/'),
        holder: CredentialHolder.person,
        account: CredentialAccount(login: 'ada'),
        kind: 'token',
        source: 'VAULT',
        protected: true,
        present: true,
      ),
    ]);

    expect(said(tester, 'described token-gitlab'), contains('ada, not confirmed'));
    expect(said(tester, 'unconfirmed token-gitlab'), contains('could not say whose it is'));
    expect(said(tester, 'instance token-gitlab'), 'https://gitlab.example/ (git), every service');
  });

  // Harm: a credential with no account reads as one with a good account.
  testWidgets('a credential with no account says none, and shows no unconfirmed note', (tester) async {
    await show(tester, const [_key]);

    expect(said(tester, 'described key-github'), contains('no account'));
    expect(find.byKey(const ValueKey<String>('unconfirmed key-github')), findsNothing);
  });

  // Harm: forgetting sends an address, and the machine forgets another credential of the same instance or none.
  testWidgets('forgetting a row sends its id', (tester) async {
    final forgotten = await show(tester, const [_key]);

    await tester.tap(find.byKey(const Key('connections-menu')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.textContaining('Forget key-github'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(forgotten, ['key-github']);
  });
}
