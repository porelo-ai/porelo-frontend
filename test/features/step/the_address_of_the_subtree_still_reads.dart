import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the address of the subtree {'vendor/lib'} still reads {'https://example.org/lib.git'}
Future<void> theAddressOfTheSubtreeStillReads(WidgetTester tester, String directory, String address) async {
  final field = tester.widget<TextField>(find.byKey(ValueKey<String>('subtree-address $directory')));
  expect(field.controller!.text, address);
}
