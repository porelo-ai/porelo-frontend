import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart'
    show CredentialChecked, CredentialHolder, CredentialInstance, CredentialNeed, CredentialRecord;
import 'package:porelo_frontend/src/app/declared_hand_on.dart' show HandOverStep;
import 'package:porelo_frontend/src/app/host_token_sources.dart';
import 'package:porelo_frontend/src/app/organization_source.dart' show OrganizationRefused, hostFilesInTheWay;

import '../features/support/credentials.dart' show checkingAmong;

const _declared = CredentialRecord(
  id: 'org-token',
  kind: 'token',
  holder: CredentialHolder.person,
  instance: CredentialInstance(adapter: 'github', address: 'https://forge.example.org/', path: 'acme/'),
  source: 'VAULT',
  present: true,
);

HostTokenSources _sources({
  required Future<List<CredentialRecord>> Function() declarations,
  Future<bool> Function(String address)? hasKept,
}) => HostTokenSources(
  forge: 'GitHub',
  repository: 'https://forge.example.org/acme/porelo.git',
  address: 'forge.example.org',
  check: checkingAmong(declarations),
  hasKept: hasKept ?? (_) async => false,
  secrets: () => null,
);

void main() {
  // Harm: the machine's row keeps saying it waits for a first token after the token was given, until a Refresh.
  test('a token the host took has the machine asked once again; one it did not take does not', () async {
    var heard = 0;
    String? why;
    final step = HostTokenStep(
      host: 'orchard',
      sources: _sources(declarations: () async => [_declared]),
      connect: () async {},
      give: (_) async => why,
      heard: () async => heard++,
    );
    addTearDown(step.dispose);
    await step.ask();
    final found = step.offered!;
    why = 'orchard was given no token: refused';
    await step.giveFrom(found);
    expect(heard, 0);
    why = null;
    await step.giveFrom(found);
    expect(step.given, isTrue);
    expect(heard, 1);
  });

  // Harm: the token's page closed while the hand-over runs throws once it ends, and the machine that took the token is
  // never asked again, so its row keeps saying it waits for one.
  test('a step disposed while it hands the token over still has the host asked once it took it', () async {
    var heard = 0;
    final held = Completer<String?>();
    final step = HostTokenStep(
      host: 'orchard',
      sources: _sources(declarations: () async => [_declared]),
      connect: () async {},
      give: (_) => held.future,
      heard: () async => heard++,
    );
    await step.ask();
    final running = step.giveFrom(step.offered!);
    step.dispose();
    held.complete(null);
    await running;
    expect(heard, 1);
  });

  // Harm: a page closed while the hand-over runs answers before it ended: the machine reads as free to be given a second
  // token while the first is still handed over, and a hand-over refused after the close as given.
  test('the end of a running hand-over is awaited, the host asked after it included', () async {
    var heard = 0;
    final held = Completer<String?>();
    final step = HostTokenStep(
      host: 'orchard',
      sources: _sources(declarations: () async => [_declared]),
      connect: () async {},
      give: (_) => held.future,
      heard: () async => heard++,
    );
    addTearDown(step.dispose);
    await step.ask();
    unawaited(step.giveFrom(step.offered!));
    var ended = false;
    unawaited(step.handOverEnded().then((_) => ended = true));
    await pumpEventQueue();
    expect(ended, isFalse);
    held.complete(null);
    await step.handOverEnded();
    expect(ended, isTrue);
    expect(heard, 1);
  });

  // Harm: a give while the sources are asked again, or after the host took a token, mints the host a second token
  // and revokes the one it took.
  test('a step asking its sources, or one whose host took a token, gives nothing more', () async {
    var gives = 0;
    final asking = Completer<void>();
    final step = HostTokenStep(
      host: 'orchard',
      sources: _sources(declarations: () async => [_declared]),
      connect: () => asking.future,
      give: (_) async {
        gives++;
        return null;
      },
    );
    addTearDown(step.dispose);
    asking.complete();
    await step.ask();
    final offered = step.offered!;
    final again = Completer<void>();
    final stepAgain = HostTokenStep(
      host: 'orchard',
      sources: _sources(declarations: () async => [_declared]),
      connect: () => again.future,
      give: (_) async {
        gives++;
        return null;
      },
    );
    addTearDown(stepAgain.dispose);
    final asked = stepAgain.ask();
    await stepAgain.giveFrom(offered);
    expect(gives, 0, reason: 'nothing is given while the sources are asked');
    again.complete();
    await asked;
    await step.giveFrom(offered);
    await step.giveFrom(offered);
    expect(gives, 1, reason: 'a host that took a token is given none more');
  });

  // Harm: the second ask for a token takes three steps where this computer's vault declares it and one press would do,
  // or gives a token at once from a source the person did not see.
  test('the declared vault entry is given at once; with none found here, the page is the way', () async {
    final gave = <TokenSource>[];
    HostTokenStep step(Future<List<CredentialRecord>> Function() declarations, {bool kept = false}) => HostTokenStep(
      host: 'orchard',
      sources: _sources(declarations: declarations, hasKept: (_) async => kept),
      connect: () async {},
      give: (answer) async {
        gave.add(answer.source);
        return null;
      },
    );
    final declared = step(() async => [_declared]);
    addTearDown(declared.dispose);
    expect(await declared.giveAtOnce(), isTrue);
    expect(declared.given, isTrue);
    expect(gave, [TokenSource.declared]);
    final keptOnly = step(() async => const [], kept: true);
    addTearDown(keptOnly.dispose);
    expect(await keptOnly.giveAtOnce(), isFalse, reason: 'a kept token is given from its page, where it is named');
    expect(gave, [TokenSource.declared]);
  });

  // Harm: a machine that cannot be asked afterwards makes a token it took read as not given.
  test('a host that cannot be asked after taking the token still counts as given', () async {
    final step = HostTokenStep(
      host: 'orchard',
      sources: _sources(declarations: () async => [_declared]),
      connect: () async {},
      give: (_) async => null,
      heard: () async => throw Exception('not connected'),
    );
    addTearDown(step.dispose);
    await step.ask();
    await step.giveFrom(step.offered!);
    expect(step.given, isTrue);
    expect(step.problem, isNull);
  });

  // Harm: the declared hand-over's steps are said out of order or not at all, or a press says steps it does not run.
  test('the declared hand-over says each step as it begins, and a press says none', () async {
    final steps = <HandOverStep>[];
    final step = HostTokenStep(
      host: 'orchard',
      sources: _sources(declarations: () async => [_declared]),
      connect: () async {},
      give: (_) async => null,
      heard: () async {},
    );
    addTearDown(step.dispose);
    expect(await step.handOnDeclared(onStep: steps.add), DeclaredGiving.given);
    expect(steps, HandOverStep.values, reason: 'in the order they run');

    // The same step, refused when handed on by itself and then given by a press: the press says nothing.
    String? why = 'orchard was given no token: refused';
    final pressed = HostTokenStep(
      host: 'orchard',
      sources: _sources(declarations: () async => [_declared]),
      connect: () async {},
      give: (_) async => why,
      heard: () async {},
    );
    addTearDown(pressed.dispose);
    final heard = <HandOverStep>[];
    expect(await pressed.handOnDeclared(onStep: heard.add), DeclaredGiving.refused);
    expect(heard, [HandOverStep.connecting, HandOverStep.readingDeclared, HandOverStep.handingOn]);
    why = null;
    await pressed.ask();
    await pressed.giveFrom(pressed.offered!);
    expect(pressed.given, isTrue);
    expect(heard, hasLength(3), reason: 'nothing more is said for a press');
  });

  // Harm: a machine set up again stops on this computer's SSH files of its earlier setup, and the person is told it could
  // not be reached, so they look at a machine that answers instead of at the files in the way.
  test('files of an earlier setup in the way are named as that, a failed connection still as unreachable', () async {
    const inTheWay = OrganizationRefused(
      '/config/porelo/ssh/orchard.conf.known_hosts already exists and differs or is not a regular file',
      reason: hostFilesInTheWay,
    );
    for (final hands in [false, true]) {
      Object failure = inTheWay;
      final step = HostTokenStep(
        host: 'orchard',
        sources: _sources(declarations: () async => [_declared]),
        connect: () async => throw failure,
        give: (_) async => null,
        heard: () async {},
      );
      addTearDown(step.dispose);
      Future<void> run() => hands ? step.handOnDeclared() : step.ask();

      await run();
      expect(
        step.problem,
        startsWith('The SSH files of an earlier setup of orchard are in the way: '),
        reason: '$hands',
      );
      expect(step.problem, contains('orchard.conf.known_hosts already exists'));
      expect(step.problem, isNot(contains('could not be reached')));

      failure = const OrganizationRefused('The connection to orchard could not be opened.');
      await run();
      expect(step.problem, startsWith('orchard could not be reached'), reason: '$hands');
    }
  });

  // Harm: a source that could not be asked counts as holding no token, and the person is sent to sign in when the cause
  // is a daemon or a store that did not answer.
  test('a source that throws is said as failed, with its words, never as none', () async {
    final answers = await _sources(
      declarations: () async => throw const DeclarationsUnread("This computer's Porelo (porelod) did not answer: gone"),
      hasKept: (_) async => throw Exception('the secret store is locked'),
    ).ask();
    expect(answers.map((each) => each.source), [TokenSource.declared, TokenSource.kept, TokenSource.secretsFile]);
    expect(answers[0].state, TokenSourceState.failed);
    expect(answers[0].words, contains('did not answer'));
    expect(answers[1].state, TokenSourceState.failed);
    expect(answers[1].words, contains('the secret store is locked'));
    expect(answers[2].state, TokenSourceState.none);
  });

  // Harm: a token the vault declares is not offered, and the person is sent to sign in for one already there.
  test('the declared entry is found by name, and the kept token beside it', () async {
    final answers = await _sources(declarations: () async => [_declared], hasKept: (_) async => true).ask();
    expect(answers[0].state, TokenSourceState.found);
    expect(answers[0].declared?.id, 'org-token');
    expect(answers[0].words, contains('org-token'));
    expect(answers[1].state, TokenSourceState.found);
  });

  // Harm: the window picks a token by its own rule, and hands on one Porelo would not use for the organization.
  test("Porelo is asked which token answers the repository's git, and its answer is taken", () async {
    final asked = <CredentialNeed>[];
    final sources = HostTokenSources(
      forge: 'GitHub',
      repository: 'https://forge.example.org/acme/porelo.git',
      address: 'forge.example.org',
      check: (need) async {
        asked.add(need);
        return const CredentialChecked(outcome: 'READY', record: _declared);
      },
      hasKept: (_) async => false,
      secrets: () => null,
    );
    final declared = await sources.askDeclared();
    expect(declared.declared?.id, 'org-token');
    expect(
      (asked.single.address, asked.single.service, asked.single.kind, asked.single.holder.kind),
      ('https://forge.example.org/acme/porelo.git', 'git', 'token', 'PERSON'),
    );
  });

  // Harm: a shut vault or an address no adapter covers reads as no token, and the person is sent to sign in.
  for (final outcome in ['VAULT_LOCKED', 'INSTANCE_UNKNOWN', 'SOMETHING_NEW']) {
    test('$outcome is said as not answered, with Porelo\'s words, never as no token', () async {
      final sources = HostTokenSources(
        forge: 'GitHub',
        repository: 'https://forge.example.org/acme/porelo.git',
        address: 'forge.example.org',
        check: (_) async => CredentialChecked(outcome: outcome, detail: 'as Porelo says it'),
        hasKept: (_) async => false,
        secrets: () => null,
      );
      final declared = await sources.askDeclared();
      expect(declared.state, TokenSourceState.failed);
      expect(declared.words, allOf(contains(outcome), contains('as Porelo says it')));
    });
  }

  // Harm: an entry declared but absent reads as no declaration, and the person is not told which one to fill.
  test('an entry declared but not there is named as that', () async {
    final answers = await _sources(
      declarations: () async => [
        const CredentialRecord(
          id: 'org-token',
          kind: 'token',
          holder: CredentialHolder.person,
          instance: CredentialInstance(adapter: 'github', address: 'https://forge.example.org/', path: 'acme/'),
          source: 'VAULT',
          present: false,
        ),
      ],
    ).ask();
    expect(answers[0].state, TokenSourceState.none);
    expect(answers[0].words, contains('org-token is recorded'));
  });

  // Harm: the kept token is looked up under the repository's address, where none is ever kept, or the declared entry is
  // matched against a bare host, which no declaration's prefix fits: a token that is there is said to be missing.
  test('a declared entry is matched on the repository, a kept token asked for by its forge', () async {
    final asked = <String>[];
    final answers = await _sources(
      declarations: () async => const [_declared],
      hasKept: (address) async {
        asked.add(address);
        return address == 'forge.example.org';
      },
    ).ask();
    expect(answers[0].state, TokenSourceState.found);
    expect(asked, ['forge.example.org']);
    expect(answers[1].state, TokenSourceState.found);
  });
}
