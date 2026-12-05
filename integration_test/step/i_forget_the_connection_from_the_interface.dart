import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/e2e.dart';

/// Usage: I forget the connection {'https://e2e.invalid/'} from the interface
Future<void> iForgetTheConnectionFromTheInterface(WidgetTester tester, String match) async {
  // A row is named by its credential's id; the row's second line names the instance it is for, as the person gave it.
  final line = find.byWidgetPredicate(
    (each) =>
        each is Text &&
        each.key is ValueKey<String> &&
        (each.key! as ValueKey<String>).value.startsWith('instance ') &&
        (each.data ?? '').startsWith('$match ('),
  );
  await pumpUntil(tester, () => line.evaluate().isNotEmpty, what: 'the credential for $match listed');
  final id = (tester.widget<Text>(line.first).key! as ValueKey<String>).value.substring('instance '.length);
  await tapInTheConnectionsMenu(tester, 'forget $id');
  await pumpUntil(
    tester,
    () => find.byKey(const Key('connections-forgotten')).evaluate().isNotEmpty,
    timeout: const Duration(seconds: 30),
    what: 'the machine to say what forgetting did',
  );
}
