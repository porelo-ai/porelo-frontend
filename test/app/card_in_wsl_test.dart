import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/card_in_wsl.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/identity.dart';
import 'package:porelo_frontend/src/app/run_here.dart';
import 'package:porelo_frontend/src/app/run_porelo.dart';
import 'package:porelo_frontend/src/ui/identity_view.dart';

const _key = 'SHA256:BvxPEqOldOldOldOldOldOldOldOldOldOldOldOldX';
const _otherKey = 'SHA256:CvxPEqNewNewNewNewNewNewNewNewNewNewNewNewX';
const _address = 'git@forge.example.org:acme/porelo-org.git';

/// What `porelo org --json` answers for [address]: the address without its user, and beside it the settings as written,
/// unless [settings] says otherwise.
Ran _reads(String address, {String? settings}) => _says({
  'address': address.replaceFirst(RegExp(r'[^/@]*@'), ''),
  'settings': settings ?? 'adapter: git\nsettings:\n  repository: $address\n  forge_adapter: forgejo\n',
});

Ran _says(Object answer) => (code: 0, out: jsonEncode(answer), err: '');
Ran _refuses(int code, String reason, String words) =>
    (code: code, out: jsonEncode({'reason': reason, 'words': words}), err: '');

Map<String, Object?> _card({
  String login = 'alice',
  String fingerprint = _key,
  String agent = 'holds',
  bool revoked = false,
  String? refused,
  int? daysLeft = 35,
}) => {
  'login': login,
  'name': 'Alice Example',
  'email': null,
  'fingerprint': fingerprint,
  'key': 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOldKey',
  'created': '2026-11-30',
  'expires': '2027-01-30',
  if (daysLeft != null) ...{'days_left': daysLeft, 'renew_due': daysLeft <= 7},
  'predecessor': null,
  'card': 'login: "$login"\n',
  'agent': agent,
  'agent_holds_key': agent == 'holds',
  'revoked': revoked,
  'card_refused': refused,
  'organization': <Object?>[],
  'forge': null,
  'pending': <Object?>[],
};

/// A Windows account beside a distribution, each with its own card, organization and agent.
class _Computer {
  Ran inTheDistribution = _says(_card());
  Ran organizationThere = _reads(_address);
  Map<String, Object?>? kept;
  List<String>? served = [_key];
  String? organization;
  String? setUpRefuses;

  /// Whether more than one adapter on Windows fits the forge.
  bool severalFit = false;
  Map<String, Object?>? setUpKeeps = _card();
  Map<String, Object?>? createKeeps;
  final there = <String>[];
  final here = <String>[];

  /// Whether the card Windows keeps now is said to be the distribution's, in use.
  Future<bool> works() async =>
      kept != null &&
      card.worksWith(
        await Identity(run: (program, arguments, {inDirectory, environment = const {}, input}) async => _says(kept!))
            .show(),
      );

  late final identity = Identity(run: _here);
  late final card = CardInWsl(
    distribution: 'Ubuntu',
    there: (program, arguments, {inDirectory, environment = const {}, input}) async {
      there.add([program, ...arguments].join(' '));
      return arguments.first == 'org' ? organizationThere : inTheDistribution;
    },
    here: identity,
    organizationHere: () async => organization,
    choose: (address, {forgeAdapter}) async {
      here.add('setup $address${forgeAdapter == null ? '' : ' --forge-adapter $forgeAdapter'}');
      if (setUpRefuses case final words?) return (words: words, severalAdapters: false);
      if (severalFit && organization == null && forgeAdapter == null) {
        return (words: 'several installed forge adapters fit', severalAdapters: true);
      }
      organization = address;
      kept = setUpKeeps;
      return null;
    },
  );

  Future<Ran> _here(
    String program,
    List<String> arguments, {
    String? inDirectory,
    Map<String, String> environment = const {},
    String? input,
  }) async {
    here.add(arguments.join(' '));
    switch (arguments[1]) {
      case 'show':
        return kept == null ? _refuses(65, 'no-identity', 'no card is kept') : _says(kept!);
      case 'keys':
        return served == null
            ? _refuses(69, 'agent-absent', 'no agent answers')
            : _says({
                'keys': [
                  for (final key in served!)
                    {
                      'fingerprint': key,
                      'key': 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOldKey',
                      'comment': '',
                      'usable': true,
                      'reason': null,
                      'login': null,
                      'key_listed': null,
                    },
                ],
              });
      case 'create':
        kept = createKeeps;
        return _says({
          'login': 'alice',
          'fingerprint': _key,
          'key': 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOldKey',
          'card': 'login: "alice"\n',
          'agent': 'holds',
          'forge': null,
          'next': <String>[],
        });
    }
    return (code: 70, out: '', err: '');
  }
}

void main() {
  test('the press ends with the same login and key, and writes nothing in the distribution', () async {
    final computer = _Computer();
    await computer.card.look();
    await computer.card.use();
    expect((await computer.works(), computer.card.problem), (true, null));
    expect(computer.there.toSet(), {'porelo identity show --json', 'porelo org --json'});
    expect(computer.here, ['identity keys --json', 'setup $_address --forge-adapter forgejo', 'identity show --json']);
  });

  // Harm: a card nobody can sign with is set up, or the person is told of KeePassXC while the service does not run.
  test('a key that is not served and an agent that is not there are said each, and nothing is set up', () async {
    for (final (served, words) in [
      (<String>[_otherKey], contains('Open the KeePassXC database that holds your key $_key')),
      (null, startsWith("Windows' ssh agent is not running.")),
    ]) {
      final computer = _Computer()..served = served;
      await computer.card.look();
      await computer.card.use();
      expect(computer.card.problem, words);
      expect(await computer.works(), isFalse);
      expect(computer.here, ['identity keys --json']);

      computer.served = [_key];
      await computer.card.use();
      expect((await computer.works(), computer.card.problem), (true, null));
    }
  });

  // Harm: with KeePassXC as it is installed a person opens the database, presses again and reads the same without end.
  test('a key that is not served names the settings of KeePassXC that serve it', () async {
    final computer = _Computer()..served = [];
    await computer.card.look();
    await computer.card.use();
    expect(
      computer.card.problem,
      'Open the KeePassXC database that holds your key $_key in KeePassXC on Windows, then press Try again. '
      'If it stays like this, turn on "Enable SSH Agent integration" with "Use OpenSSH" in KeePassXC\'s settings under '
      'SSH Agent, and open the database again.',
    );
  });

  // Harm: another person's card, or one nothing can be signed with, is shown as the person's own.
  test('only the same card in good order is shown as done', () async {
    for (final (what, kept, words) in [
      ('another login', _card(login: 'bob'), 'bob'),
      ('another key', _card(fingerprint: _otherKey), _otherKey),
      ('a revoked key', _card(revoked: true), 'revoked'),
      ('a refused card', _card(refused: 'bad signature'), 'bad signature'),
      ('an ended card', _card(daysLeft: -2), 'renewed'),
      ('a card of unknown days', _card(daysLeft: null), 'does not say whether'),
      ('a key taken out of the agent', _card(agent: 'not-held'), 'Open the KeePassXC database'),
    ]) {
      final computer = _Computer()..setUpKeeps = kept;
      await computer.card.look();
      await computer.card.use();
      expect(await computer.works(), isFalse, reason: what);
      expect(computer.card.problem, contains(words), reason: what);
    }
  });

  // Harm: with two cards in one agent the set-up keeps none, and the press ends without a card.
  test('of several cards in the agent the one of the distribution is kept', () async {
    final computer = _Computer()
      ..served = [_otherKey, _key]
      ..setUpKeeps = null
      ..createKeeps = _card();
    await computer.card.look();
    await computer.card.use();
    expect(await computer.works(), isTrue);
    expect(computer.here, contains('identity create --login alice --key $_key --json'));
  });

  // Harm: the organization a person works in on Windows is replaced by a press that spoke of their card only.
  test('another organization on Windows stays, and the same one under its other address is no other', () async {
    const elsewhere = 'git@forge.example.org:other/porelo-org.git';
    final computer = _Computer()..organization = elsewhere;
    await computer.card.look();
    await computer.card.use();
    expect(computer.card.problem, allOf(contains(elsewhere), contains(_address)));
    expect(computer.here.where((each) => each.startsWith('setup')), isEmpty);

    final same = _Computer()
      ..organizationThere = _reads('https://forge.example.org/acme/porelo-org')
      ..organization = 'forge.example.org:acme/porelo-org.git';
    await same.card.look();
    await same.card.use();
    expect(await same.works(), isTrue);
    expect(same.here, contains('setup $_address'));
  });

  // Harm: the press hands over an address without its user, or no adapter, and fails for every organization over ssh.
  test('the address and the adapter are taken from the settings, and an address without a user gets git@', () async {
    for (final (what, answer, setup) in [
      (
        'the settings',
        _reads('ssh://git@forge.example.org:2222/acme/o.git'),
        'ssh://git@forge.example.org:2222/acme/o.git --forge-adapter forgejo',
      ),
      (
        'settings without an adapter',
        _reads(_address, settings: 'adapter: git\nsettings:\n  repository: $_address\n'),
        _address,
      ),
      (
        'another store',
        _reads(_address, settings: 'adapter: other\nsettings:\n  repository: x\n  forge_adapter: y\n'),
        _address,
      ),
      ('settings that do not read', _reads(_address, settings: 'adapter: [git'), _address),
      (
        'an adapter that is an option',
        _reads(_address, settings: 'adapter: git\nsettings:\n  repository: $_address\n  forge_adapter: --replace\n'),
        _address,
      ),
      (
        'no settings, over ssh',
        _says({'address': 'ssh://forge.example.org/acme/o.git'}),
        'ssh://git@forge.example.org/acme/o.git',
      ),
      (
        'no settings, over https',
        _says({'address': 'https://forge.example.org/acme/o.git'}),
        'https://forge.example.org/acme/o.git',
      ),
    ]) {
      final computer = _Computer()..organizationThere = answer;
      await computer.card.look();
      await computer.card.use();
      expect(computer.card.problem, isNull, reason: what);
      expect(computer.here, contains('setup $setup'), reason: what);
    }
  });

  // Harm: where several adapters fit, the press ends at a refusal that names an option no button has.
  test('where several adapters fit it leads to Organizations, and goes on once one is chosen there', () async {
    final computer = _Computer()
      ..severalFit = true
      ..organizationThere = _says({'address': 'forge.example.org:acme/porelo-org.git'});
    await computer.card.look();
    await computer.card.use();
    expect(computer.card.problem, allOf(contains('Several forge adapters'), contains('under Organizations')));
    expect(await computer.works(), isFalse);
    // Windows answers its own organization without the user too.
    computer.organization = 'forge.example.org:acme/porelo-org.git';
    await computer.card.use();
    expect((await computer.works(), computer.card.problem), (true, null));
    expect(computer.here, contains('setup $_address'));
  });

  test('two addresses are one repository only where host, path and port agree', () {
    expect(sameOrganizationAddress(_address, 'forge.example.org:acme/porelo-org.git'), isTrue);
    expect(sameOrganizationAddress('ssh://forge.example.org/acme/porelo-org.git', _address), isTrue);
    expect(sameOrganizationAddress('other.example.org:acme/porelo-org.git', _address), isFalse);
    expect(sameOrganizationAddress(_address, 'ssh://git@forge.example.org/acme/porelo-org'), isTrue);
    expect(sameOrganizationAddress(_address, 'https://forge.example.org:8443/acme/porelo-org.git'), isTrue);
    expect(sameOrganizationAddress(_address, 'ssh://git@forge.example.org:2222/acme/porelo-org.git'), isFalse);
    expect(sameOrganizationAddress(_address, 'https://forge.example.com/acme/porelo-org.git'), isFalse);
    expect(sameOrganizationAddress(_address, 'https://forge.example.org/acme/other.git'), isFalse);
  });

  test('a refused set-up is said in its own words, and a distribution without an organization in ours', () async {
    final refused = _Computer()..setUpRefuses = 'It is private. Name it as $_address.';
    await refused.card.look();
    await refused.card.use();
    // Harm: the person is told an address, and neither where to name it nor what to do then.
    expect(
      refused.card.problem,
      'It is private. Choose the organization in Ubuntu by its address $_address, then press Try again.',
    );

    final none = _Computer()..organizationThere = _refuses(65, 'no-organization', 'none');
    await none.card.look();
    await none.card.use();
    expect(none.card.problem, contains('reads no Porelo organization'));
    expect(none.here, isEmpty);
  });

  // Harm: a password in the address stands on the page or in a process's arguments, or an option is run.
  test('an answer that is no plain address, login or key is taken no further, and never quoted', () async {
    for (final address in [
      'https://alice:s3cret@forge.example.org/acme/porelo-org.git',
      'https://s3cret@forge.example.org/acme/porelo-org.git',
      'ssh://git:s3cret@forge.example.org/acme/porelo-org.git',
      'https://forge.example.org/acme/porelo-org.git?token=s3cret',
      '--upload-pack=s3cret',
      'git@forge.example.org:acme/s3cret\n',
    ]) {
      for (final answer in [
        _says({'address': address}),
        _reads(
          address,
          settings: jsonEncode({
            'adapter': 'git',
            'settings': {'repository': address},
          }),
        ),
      ]) {
        final computer = _Computer()..organizationThere = answer;
        await computer.card.look();
        await computer.card.use();
        expect(computer.card.problem, allOf(isNotNull, isNot(contains('s3cret'))), reason: address);
        expect(computer.here, isEmpty, reason: address);
        // Harm: the person is told that nothing was taken over, and neither why nor what to do.
        expect(
          computer.card.problem,
          allOf(contains('only a plain https or ssh address is'), endsWith('then press Try again.')),
          reason: address,
        );
      }
    }
    for (final card in [_card(login: '--config=x'), _card(fingerprint: '--help')]) {
      final computer = _Computer()..inTheDistribution = _says(card);
      await computer.card.look();
      expect(computer.card.card, isNull);
      expect(computer.card.problem, contains('is not known'));
    }
  });

  // Harm: after the press Windows answers another key or a revoked card, and the page still says it is the same.
  test('a later answer is held against the card that was taken over', () async {
    final computer = _Computer();
    await computer.card.look();
    await computer.card.use();
    expect(await computer.works(), isTrue);
    for (final later in [_card(fingerprint: _otherKey), _card(revoked: true), _card(agent: 'absent')]) {
      computer.kept = later;
      expect(await computer.works(), isFalse);
    }
  });

  // Harm: a person who left the page finds an organization chosen that they did not see chosen.
  test('a page left while the press asks writes nothing more', () async {
    final computer = _Computer();
    await computer.card.look();
    final press = computer.card.use();
    computer.card.dispose();
    await press;
    expect(computer.here.where((each) => each.startsWith('setup')), isEmpty);
  });

  // Harm: a distribution that failed to answer is taken for one without a card, and a second card is made.
  test('no card, no Porelo and no answer are told apart', () async {
    for (final (answer, words) in [
      (_refuses(65, 'no-identity', 'none'), isNull),
      ((code: 127, out: '', err: ''), isNull),
      (_refuses(70, 'internal', 'It broke.'), contains('It broke.')),
      ((code: 0, out: 'x', err: ''), contains('is not known')),
    ]) {
      final computer = _Computer()..inTheDistribution = answer;
      await computer.card.look();
      expect((computer.card.looked, computer.card.card), (true, null));
      expect(computer.card.problem, words);
    }
  });

  // Harm: looking for a card starts a distribution the person stopped, or fails the page.
  test('a stopped distribution is not started and offers nothing', () async {
    final before = desk;
    desk = Desk.of('windows', const {'SystemRoot': r'C:\Windows'});
    addTearDown(() => desk = before);
    final started = <String>[];
    final entered = <String>[];
    final card = CardInWsl(
      distribution: 'Ubuntu',
      there: poreloRunner(
        distribution: () => 'Ubuntu',
        whyNotNow: (_) async => 'Ubuntu is stopped.',
        run: (program, arguments, {inDirectory, environment = const {}, input, encoding = utf8}) async {
          entered.add([program, ...arguments].join(' '));
          return (code: 0, out: '{}', err: '');
        },
      ),
      here: Identity(
        run: (program, arguments, {inDirectory, environment = const {}, input}) async {
          started.add(program);
          return (code: 70, out: '', err: '');
        },
      ),
      organizationHere: () async => null,
      choose: (_, {forgeAdapter}) async => null,
    );
    await card.look();
    await card.use();
    expect((card.looked, card.card, card.problem), (true, null, null));
    expect(started, isEmpty);
    expect(entered, isEmpty, reason: 'any command run in it would start it');
  });

  group('the page', () {
    Future<void> open(WidgetTester tester, _Computer computer, {bool wsl = true, VoidCallback? choose}) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: IdentityPage(
              model: IdentityModel(computer.identity),
              cardInWsl: wsl ? () => computer.card : null,
              chooseOrganization: choose,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    // Harm: a person who has a card is led to make a second one.
    testWidgets('offers the card of the distribution in place of a new one, and says so once done', (tester) async {
      final computer = _Computer()..served = [];
      await open(tester, computer);
      expect(find.text('You already have a card in Ubuntu.'), findsOneWidget);
      expect(find.text('Make my card…'), findsNothing);
      await tester.tap(find.text('Use my card here'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Open the KeePassXC database that holds your key'), findsOneWidget);

      computer.served = [_key];
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('You work here as alice, with the same card as in Ubuntu.'), findsOneWidget);
      expect(find.text('Alice Example (alice)'), findsOneWidget);
    });

    // Harm: the same date and the same fault stand on the page twice, and the person looks for a second card.
    testWidgets('that the card ended is said once, where it is renewed', (tester) async {
      final computer = _Computer()..setUpKeeps = _card(daysLeft: -2);
      await open(tester, computer);
      await tester.tap(find.text('Use my card here'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('identity-wsl-problem')), findsOneWidget);
      expect(find.textContaining('ended'), findsOneWidget);
      expect(find.text('Renew my card'), findsOneWidget);
    });

    // Harm: two long fingerprints in one sentence hide that the cards are two people's.
    testWidgets('two different cards name the two people first, and each key on a line of its own', (tester) async {
      final computer = _Computer()..setUpKeeps = _card(login: 'bob', fingerprint: _otherKey);
      await open(tester, computer);
      await tester.tap(find.text('Use my card here'));
      await tester.pumpAndSettle();
      final lines = tester.widget<Text>(find.byKey(const Key('identity-wsl-problem'))).data!.split('\n');
      expect(lines, hasLength(3));
      expect(lines[0], allOf(contains('bob'), contains('alice'), isNot(contains('SHA256'))));
      expect(lines[1], allOf(contains('Windows'), endsWith(_otherKey)));
      expect(lines[2], allOf(contains('Ubuntu'), endsWith(_key)));
    });

    // Harm: the key goes out of the agent during the press, the card is kept, and nothing on the page goes on.
    testWidgets('a press that failed after the card was kept is tried again on the page', (tester) async {
      final computer = _Computer()..setUpKeeps = _card(agent: 'not-held');
      await open(tester, computer);
      await tester.tap(find.text('Use my card here'));
      await tester.pumpAndSettle();
      expect(find.text('Alice Example (alice)'), findsOneWidget);
      expect(find.byKey(const Key('identity-wsl-problem')), findsOneWidget);
      computer.setUpKeeps = _card();
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('You work here as alice, with the same card as in Ubuntu.'), findsOneWidget);
    });

    // Harm: the distribution keeps the card but could not say so, and the person is led to make a second one.
    testWidgets('an answer that could not be read is said and asked again, and no new card is offered', (tester) async {
      final computer = _Computer()..inTheDistribution = (code: 0, out: 'x', err: '');
      await open(tester, computer, choose: () {});
      expect(find.textContaining('Whether Ubuntu keeps your card is not known'), findsOneWidget);
      expect(find.text('Make my card…'), findsNothing);
      expect(find.textContaining('You have no card yet'), findsNothing);
      expect(find.text('Choose my organization…'), findsOneWidget);

      computer.inTheDistribution = _says(_card());
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('You already have a card in Ubuntu.'), findsOneWidget);
    });

    // Harm: the card went from the distribution, and the page leaves the person with a button that never helps.
    testWidgets('a card that is gone from the distribution leaves both ways to one', (tester) async {
      final computer = _Computer();
      await open(tester, computer, choose: () {});
      computer.inTheDistribution = _refuses(65, 'no-identity', 'none');
      await tester.tap(find.text('Use my card here'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Ubuntu keeps no card any more'), findsOneWidget);
      expect(find.text('You already have a card in Ubuntu.'), findsNothing);
      expect(find.text('Make my card…'), findsOneWidget);
      expect(find.text('Choose my organization…'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Try again'), findsOneWidget, reason: 'one filled button leads on');
      expect(find.widgetWithText(FilledButton, 'Make my card…'), findsOneWidget);

      computer.inTheDistribution = _says(_card());
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('You already have a card in Ubuntu.'), findsOneWidget);
      expect(find.text('Make my card…'), findsNothing);
    });

    testWidgets('without a card in the distribution offers a new one, and the organization where given', (
      tester,
    ) async {
      final computer = _Computer()..inTheDistribution = _refuses(65, 'no-identity', 'none');
      await open(tester, computer);
      expect(find.text('Make my card…'), findsOneWidget);
      expect(find.text('Choose my organization…'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      var chosen = 0;
      await open(tester, _Computer(), wsl: false, choose: () => chosen++);
      expect(find.text('Make my card…'), findsOneWidget);
      await tester.tap(find.text('Choose my organization…'));
      expect(chosen, 1);
    });
  });
}
