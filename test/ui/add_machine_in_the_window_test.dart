import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/support/explanations.dart';
import '../features/support/world.dart';

/// *Add a machine* as the window opens it, over the list of machines the window holds.
void main() {
  Future<void> press(WidgetTester tester, Key key) async {
    await tester.ensureVisible(find.byKey(key));
    await tester.tap(find.byKey(key));
    await World.settle(tester);
  }

  /// Names a machine behind a forwarded socket [name], up to its last button.
  Future<void> nameASocket(WidgetTester tester, String name) async {
    World.shell.goTo(Section.machines);
    await World.settle(tester);
    await press(tester, const Key('watch-another-machine'));
    await press(tester, const Key('machine-other-ways'));
    await press(tester, const ValueKey<String>('machine-place forwarded'));
    await tester.enterText(find.byKey(const Key('machine-socket')), '/tmp/none/new.sock');
    await World.settle(tester);
    await press(tester, const Key('wizard-next'));
    await tester.enterText(find.byKey(const Key('machine-name')), name);
    await World.settle(tester);
  }

  // Harm: the reason stands on the page of another machine, so the person is not told that theirs was not added.
  testWidgets('a machine whose name was taken meanwhile is said not added on the page shown', (tester) async {
    await World.startBackend([]);
    await World.startApp(tester);
    await World.settle(tester);
    await closeTheExplanations(tester);
    await nameASocket(tester, 'build');
    await World.machines.add(const Machine(name: 'build', socketPath: '/tmp/none/other.sock'));
    await World.settle(tester);
    await press(tester, const Key('wizard-add'));
    expect(find.text('build was not added: a machine called build is on the list already.'), findsOneWidget);
    expect(World.machines.all.singleWhere((each) => each.name == 'build').socketPath, '/tmp/none/other.sock');
  });

  // Harm: the window does not tell the wizard of a saved host that cannot be read, and its name is taken.
  testWidgets('a name of a saved machine that cannot be read is refused', (tester) async {
    await World.startBackend([]);
    await World.startApp(tester);
    await World.store.write({
      ...await World.store.read(),
      'machines': [
        <String, Object?>{
          'name': 'build',
          'host': 'build',
          'hostCard': {'name': 'build', 'login': 'porelo_alice'},
        },
      ],
    });
    await World.restartApp(tester);
    await World.settle(tester);
    await closeTheExplanations(tester);
    await nameASocket(tester, 'build');
    expect(find.text('A saved machine called build cannot be read. Choose another name.'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('wizard-add'))).onPressed, isNull);
  });
}
