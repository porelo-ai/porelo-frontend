import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/step/i_ask_to_close_it.dart';
import '../features/support/world.dart';

/// What the closing question says, all of it.
String _said(WidgetTester tester) => tester
    .widgetList<Text>(find.descendant(of: find.byType(AlertDialog), matching: find.byType(Text)))
    .map((each) => each.data ?? '')
    .join('\n');

void main() {
  // Harm: somebody who reads that nothing runs shuts a machine down that is still at work, or a computer it needs.
  testWidgets('with a machine that was not read, closing says that what runs there is not known', (tester) async {
    await World.startBackend(const <Task>[]);
    World.backend.absent = const Disconnected('Nothing answers here.');
    await World.startApp(tester);
    World.shell.goTo(Section.work);
    await World.settle(tester);
    expect(find.textContaining('Not read'), findsWidgets, reason: 'the page behind it says so');
    await iAskToCloseIt(tester);
    expect(_said(tester), isNot(contains('Nothing is running.')));
    expect(_said(tester), isNot(contains('No work is running.')));
    expect(_said(tester), contains('What runs on ${World.machines.current.name} is not known'));
  });

  // Harm: the work of the machines that answered reads as all there is.
  testWidgets('beside work that runs, closing names the machine that was not read', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    World.elsewhere.absent = const Disconnected('Nothing answers there.');
    await World.machines.add(const Machine(name: 'elsewhere', socketPath: '/tmp/elsewhere.sock'));
    await World.settle(tester);
    await iAskToCloseIt(tester);
    expect(_said(tester), contains('porelo-checkout-shell'));
    expect(_said(tester), contains('elsewhere is not known'));
  });

  // Harm: a machine read as empty is called unknown, and nobody believes the sentence any more.
  testWidgets('with every machine read and no work, closing says that nothing runs', (tester) async {
    await World.startBackend(const <Task>[]);
    await World.startApp(tester);
    await iAskToCloseIt(tester);
    expect(_said(tester), contains('Nothing is running.'));
    expect(_said(tester), isNot(contains('not known')));
  });
}
