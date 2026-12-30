import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/ui/repositories_view.dart';

import '../features/support/world.dart';
import '../support/forge_accounts.dart';

Future<void> _show(WidgetTester tester, FakeBackend? machine) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: RepositoriesDialog(machine: machine, machineName: 'build'),
      ),
    ),
  );
  await World.settle(tester);
}

void main() {
  // Harm: a machine nobody reached is taken for one whose accounts reach no repository.
  testWidgets('a machine not reached lists nothing and says so', (tester) async {
    await _show(tester, null);
    expect(find.byKey(const Key('repositories-not-reached')), findsOneWidget);
    expect(find.textContaining('serve no repository'), findsNothing);
  });

  // Harm: a repository of a forge that refused, or one behind the first page, is taken for one that does not exist.
  testWidgets('a refusal is said and the rest of the list is offered', (tester) async {
    final machine = FakeBackend([]);
    addTearDown(machine.stop);
    machine.sources
      ..rows = 1
      ..reached = [reachedAt('github.com', 'acme/api'), reachedAt('github.com', 'acme/web')]
      ..refusing = const [ForgeRefusal(instance: 'https://forge.example.org/', reason: 'unreachable', detail: '')];
    await _show(tester, machine);
    expect(find.byKey(const ValueKey<String>('repositories-refused 0')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('repository acme/web')), findsNothing);
    await World.tapInView(tester, 'list-more repositories');
    expect(find.byKey(const ValueKey<String>('repository acme/web')), findsOneWidget);
  });

  // Harm: a locked vault is taken for accounts that reach no repository.
  testWidgets('an empty list with a refusal does not say that the forges serve nothing', (tester) async {
    final machine = FakeBackend([]);
    addTearDown(machine.stop);
    machine.sources
      ..reached = []
      ..refusing = const [ForgeRefusal(instance: '', reason: 'vault-locked', detail: '')];
    await _show(tester, machine);
    expect(find.byKey(const ValueKey<String>('repositories-refused 0')), findsOneWidget);
    expect(find.textContaining('serve no repository'), findsNothing);
  });
}
