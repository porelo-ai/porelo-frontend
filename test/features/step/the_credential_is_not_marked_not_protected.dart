import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Usage: the credential {'key-github'} is not marked not protected
Future<void> theCredentialIsNotMarkedNotProtected(WidgetTester tester, String id) async {
  expect(find.byKey(ValueKey<String>('connection $id')), findsOneWidget);
  expect(find.byKey(ValueKey<String>('not-protected $id')), findsNothing);
}
