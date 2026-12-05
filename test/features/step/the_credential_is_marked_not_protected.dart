import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Usage: the credential {'token-gitlab'} is marked not protected
Future<void> theCredentialIsMarkedNotProtected(WidgetTester tester, String id) async {
  expect(find.byKey(ValueKey<String>('not-protected $id')), findsOneWidget);
}
