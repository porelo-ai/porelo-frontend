import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/support/tiles.dart';
import '../features/support/world.dart';
import '../support/organization_fixtures.dart';
import 'organization_actions.dart';

void main() {
  // Harm: a project the organization removed is still polled by the planner, and opened again at its next start.
  testWidgets('a project the organization removes is removed from the planner', (tester) async {
    tester.view.physicalSize = const Size(1400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await World.startBackend([]);
    await World.startApp(tester, organizationSource: FixtureOrganization(organizationFor('olive')));
    await toTheOrganization(tester, section: OrganizationSection.projects);

    await pressOrganizationAction(tester, 'removeProject/demo', settle: () => World.settle(tester));
    expect(World.planningForgot, isEmpty, reason: 'asking alone removes nothing');
    await tester.tap(find.byKey(const Key('organization-confirm')));
    await World.settle(tester);

    expect(World.planningForgot, ['demo']);
  });
}
