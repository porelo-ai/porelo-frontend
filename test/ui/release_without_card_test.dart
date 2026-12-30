import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/common.dart' as contract;
import 'package:porelo_contracts_planner/planner.dart' show StartedTaskWaitsOn;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/organization_source.dart';
import 'package:porelo_frontend/src/app/task_certifying.dart';

import '../features/step/i_tell_the_assistant.dart';
import '../features/step/i_open_the_planning_board.dart';
import '../features/step/i_start_the_assistant_with_the_agent.dart';
import '../features/step/the_work_rules_offer_the_agents_and.dart';
import '../features/support/world.dart';
import '../support/organization_fixtures.dart';
import '../support/said.dart';

const _key = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';

/// A machine whose stock nobody can certify.
class _NobodyCertifies extends FakeBackend implements CertifiesStock {
  _NobodyCertifies() : super(const []);

  @override
  Future<KeyStockAnswer> keyStock(
    String project,
    String purpose,
    int count,
    DateTime until, {
    required StockRelease release,
  }) async => KeyStockAnswer(
    wanted: [
      StockKey(
        name: 'ahead-0000000a',
        principal: 'task:$project:ahead-0000000a',
        key: _key,
        keyId: 'porelo task ahead-0000000a',
      ),
    ],
    left: 0,
    certifiers: const [],
  );

  @override
  Future<int> certifyStock(String project, String purpose, List<String> certificates) async =>
      throw StateError('nothing was certified');

  @override
  Future<bool> vaultReadable() async => true;
}

void main() {
  // Harm: a person without a card is sent to an access file their project does not have and never finds the way on, or
  // one of an organization is sent to a card that changes nothing there.
  for (final (whose, names, reads) in [
    ('of no organization', true, () => FixtureOrganization(organizationFor('pat'))),
    (
      'of a person who joined none',
      true,
      () =>
          FixtureOrganization(organizationFor('pat'))
            ..refuseReads = const OrganizationRefused('none', reason: noOrganizationReason),
    ),
    (
      'while the organization is out of reach',
      false,
      () => FixtureOrganization(organizationFor('pat'))..refuseReads = const OrganizationRefused('out of reach'),
    ),
  ]) {
    testWidgets('a start nobody can certify in a project $whose ${names ? 'names' : 'does not name'} the card', (
      tester,
    ) async {
      await World.startBackend(const []);
      World.backend = _NobodyCertifies()
        ..theProjectsItHas = [
          Project.from(said(contract.Project.fromJson, {'name': 'checkout'})),
        ];
      await World.startApp(tester, organizationSource: reads());
      await iOpenThePlanningBoard(tester);
      await theWorkRulesOfferTheAgentsAnd(tester, 'an-agent', 'other-agent');
      World.planning.assistantWaits = StartedTaskWaitsOn.noCertifiedKey;
      await iTellTheAssistant(tester, 'Let the board show who is at work');
      await iStartTheAssistantWithTheAgent(tester, 'other-agent');
      // A refused stream ends outside the test's clock.
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await World.settle(tester);

      expect(find.textContaining('Not certified: '), findsOneWidget);
      expect(find.textContaining(noCardToCertify('checkout')), names ? findsOneWidget : findsNothing);
    });
  }
}
