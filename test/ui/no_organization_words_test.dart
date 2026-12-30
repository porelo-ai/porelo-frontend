import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/organization_source.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/support/world.dart';
import '../support/organization_fixtures.dart';

/// An organization whose creation needs an adapter to be named, as Porelo's check says it.
class _SeveralFit extends FixtureOrganization implements FoundingChecks {
  _SeveralFit(super.view);

  @override
  Future<List<FoundingNeed>> checkFounding(String address, {bool replace = false, String? forgeAdapter}) async =>
      const [
        FoundingNeed(
          name: 'forge-adapter',
          state: 'missing',
          words: 'several installed forge adapters fit forge.example.org: forgejo, gitlab',
          next: 'ask with --forge-adapter NAME',
          forgeAdapters: ['forgejo', 'gitlab'],
        ),
      ];
}

void main() {
  // Harm: a person who never chose an organization is offered another one, and told to run commands in a terminal for
  // what the button and the list beside do.
  testWidgets('without an organization the page speaks of its own buttons and lists, never of a command', (
    tester,
  ) async {
    await World.startBackend(World.work);
    final source = _SeveralFit(organizationFor('mia'))
      ..refuseReads = const OrganizationRefused(
        'this machine has no organization: run porelo setup first',
        reason: 'no-organization',
      );
    await World.startApp(tester, organizationSource: source);
    World.shell.goTo(Section.organizations);
    await World.settle(tester);
    expect(find.textContaining('Choose another'), findsNothing);
    expect(find.textContaining('porelo setup'), findsNothing);
    expect(find.text('This computer reads no Porelo organization yet.'), findsOneWidget);
    expect(find.textContaining('None read — this computer reads no Porelo organization yet.'), findsOneWidget);

    await tester.tap(find.text('Choose a Porelo organization…'));
    await World.settle(tester);
    await tester.enterText(find.byKey(const Key('organization-address')), 'git@forge.example.org:acme/org.git');
    await World.settle(tester);
    source.refuseNext = const OrganizationRefused(
      'several installed forge adapters fit; name one with --forge-adapter NAME',
      reason: severalForgeAdapters,
      forgeAdapters: ['forgejo', 'gitlab'],
    );
    await tester.tap(find.byKey(const Key('organization-confirm')));
    await World.settle(tester);
    expect(find.byKey(const Key('organization-forge-adapter')), findsOneWidget);
    expect(find.textContaining('--forge-adapter'), findsNothing);
    expect(find.textContaining('Several forge adapters'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await World.settle(tester);

    await tester.tap(find.text('Create an organization…').first);
    await World.settle(tester);
    await tester.enterText(find.byKey(const Key('organization-address')), 'git@forge.example.org:acme/org.git');
    await World.settle(tester);
    await World.tapInView(tester, 'organization-founding-check');
    expect(find.byKey(const Key('organization-forge-adapter')), findsOneWidget);
    expect(find.textContaining('--forge-adapter'), findsNothing);
  });

  // Harm: with no list beside it, the person is told to choose from one.
  test('a refusal that names no adapter to choose keeps the words of Porelo', () {
    const refused = OrganizationRefused('install one that serves it', reason: severalForgeAdapters);
    expect(refused.wordsHere, 'install one that serves it');
  });
}
