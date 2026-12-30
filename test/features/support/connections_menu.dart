import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'world.dart';

/// Opens what the row of the credential [id] tells beyond its line, unless it is open.
Future<void> openTheCredential(WidgetTester tester, String id) async {
  if (find.byKey(ValueKey<String>('details $id')).evaluate().isNotEmpty) return;
  await World.reach(tester, find.byKey(ValueKey<String>('open $id')));
  await tester.tap(find.byKey(ValueKey<String>('open $id')));
  await World.settle(tester);
}

/// Opens the menu of the row of the credential [id].
Future<void> openTheMenuOf(WidgetTester tester, String id) async {
  await World.reach(tester, find.byKey(ValueKey<String>('acts $id')));
  await tester.tap(find.byKey(ValueKey<String>('acts $id')));
  await World.settle(tester);
}

/// The entry [id] of the open menu of a credential.
Finder credentialMenuEntry(String id) =>
    find.byWidgetPredicate((w) => w is MenuItemButton && w.key == ValueKey<String>(id));

/// Opens the list of the devices that open the vault, unless it is open.
Future<void> openTheDevices(WidgetTester tester) async {
  final opener = find.byKey(const Key('vault-devices'));
  if (opener.evaluate().isEmpty || find.byIcon(Icons.expand_less).hitTestable().evaluate().isNotEmpty) return;
  await World.reach(tester, opener);
  await tester.tap(opener);
  await World.settle(tester);
}
