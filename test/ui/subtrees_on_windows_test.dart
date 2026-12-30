import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/machines.dart';

import '../features/step/i_go_back_to_the_repositories.dart';
import '../features/step/i_select_the_project.dart';
import '../features/step/i_start_work_in_this_project.dart';
import '../features/step/the_project_has_the_repositories.dart';
import '../features/support/world.dart';

void main() {
  // Harm: on Windows a start is refused for a subtree of its checkout, and no row says which one or lets it be repaired.
  testWidgets('a start in a WSL distribution shows the subtrees of its checkout', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    final before = desk;
    desk = Desk.of('windows', const <String, String>{'SystemRoot': r'D:\Windows'});
    addTearDown(() {
      desk = before;
      Machine.thisComputersDistribution = null;
    });
    const ubuntu = Machine(name: 'Ubuntu', socketPath: '', kind: 'wsl', distribution: 'Ubuntu');
    await World.machines.add(ubuntu);
    World.machines.select(ubuntu);
    await World.settle(tester);
    await theProjectHasTheRepositories(tester, 'checkout', 'shop');
    World.backend.sources.hold(
      'shop',
      const Subtree(
        directory: 'vendor/lib',
        address: 'https://example.org/lib.git',
        addressFrom: 'remote',
        remote: 'lib',
        branch: 'main',
        split: 'c1',
        squashed: true,
        moved: false,
      ),
    );
    await iSelectTheProject(tester, 'checkout');
    await iStartWorkInThisProject(tester);
    await iGoBackToTheRepositories(tester);
    expect(World.starting.openedOn, same(World.machines.watching(ubuntu)!.backend));
    expect(World.starting.repository, 'shop');
    expect(World.ofTheProjectChosen(tester, 'shop'), isTrue);
    expect(find.byKey(const ValueKey<String>('subtree vendor/lib')), findsOneWidget);
  });
}
