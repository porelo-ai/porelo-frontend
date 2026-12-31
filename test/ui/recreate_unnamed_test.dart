import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/step/i_choose_from_the_menu_of_the_tile.dart';
import '../features/support/world.dart';
import '../support/said.dart';

void main() {
  // Harm: a task is lost, since the window removes what it cannot start again.
  testWidgets('recreating a task whose name within its project is not said asks nothing and says why', (tester) async {
    const name = 'porelo-checkout-shell';
    await World.startBackend(<Task>[
      for (final each in World.work)
        each.name == name
            ? Task.from(said(contract.Task.fromJson, <String, dynamic>{...wire(each), 'task': ''}))
            : each,
    ]);
    await World.startApp(tester);
    World.shell.goTo(Section.work);
    await World.settle(tester);
    await iChooseFromTheMenuOfTheTile(tester, 'Recreate it, so it picks up a newly built environment', name);
    expect(find.byKey(const Key('recreate-it')), findsNothing);
    expect(World.backend.stops, isEmpty);
    expect(World.backend.removals, isEmpty);
    expect(World.backend.starts, isEmpty);
    expect(World.fleet.status, endsWith('was not removed: the machine does not say its name within the project.'));
  });
}
