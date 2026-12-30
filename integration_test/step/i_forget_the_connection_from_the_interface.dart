import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/ui/credentials_blocks.dart';

import '../support/e2e.dart';

/// Usage: I forget the connection {'https://e2e.invalid/'} from the interface
Future<void> iForgetTheConnectionFromTheInterface(WidgetTester tester, String match) async {
  CredentialRecord? listed() => tester
      .widgetList<CredentialsBlocks>(find.byType(CredentialsBlocks))
      .expand((each) => each.records)
      .where((each) => each.instance.where == match)
      .firstOrNull;
  await pumpUntil(tester, () => listed() != null, what: 'the credential for $match listed');
  final id = listed()!.id;
  await tapInTheMenuOf(tester, id, 'remove-credential $id');
  final yes = find.byKey(const Key('remove-confirm'));
  await pumpUntil(tester, () => yes.evaluate().isNotEmpty, what: 'the question before removing');
  await tester.tap(yes);
  await pumpUntil(
    tester,
    () => find.byKey(const Key('connections-removed')).evaluate().isNotEmpty,
    timeout: const Duration(seconds: 30),
    what: 'the machine to say what removing did',
  );
}
