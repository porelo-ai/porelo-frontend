import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../features/support/world.dart';

void main() {
  // Harm: a repository row opens work without the checkout the person chose.
  testWidgets('Start work in utils4j from its Default row chooses that checkout', (tester) async {
    await World.startBackend(World.work);
    World.backend.sources.putACheckout('/home/me/utils4j', branch: 'main', origin: 'https://example.org/utils4j.git');
    await World.backend.addToDefault(checkout: '/home/me/utils4j');
    World.backend.theProjectsItHas = [...World.backend.theProjectsItHas, const Project.named(defaultProject)];
    await World.startApp(tester);
    World.shell.openProject(World.machines.current, defaultProject);
    await World.settle(tester);
    await World.tapInView(tester, 'repository-menu utils4j');
    await tester.tap(find.text('Start work in utils4j'));
    await World.settle(tester);
    await World.tapInView(tester, 'wizard-next');

    final row = find.byKey(const Key('default-repository utils4j'));
    expect(row, findsOneWidget);
    final group = find.ancestor(of: row, matching: find.byType(RadioGroup<String>));
    expect(tester.widget<RadioGroup<String>>(group).groupValue, 'utils4j');
    expect(find.text('No checkout chosen yet.'), findsNothing);
    await World.toStartStep(tester, StartPage.task);
    expect(World.starting.repository, 'utils4j');
    expect(find.byKey(const Key('start-name')), findsOneWidget);
  });
}
