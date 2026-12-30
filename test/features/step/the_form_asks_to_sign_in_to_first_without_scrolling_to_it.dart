import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: the form asks to sign in to {'An Agent'} first, without scrolling to it
Future<void> theFormAsksToSignInToFirstWithoutScrollingToIt(WidgetTester tester, String agent) async {
  await World.toStartStep(tester, StartPage.task);
  final signIn = find.byKey(const Key('start-sign-in'));
  expect(find.descendant(of: signIn, matching: find.text('Sign in to $agent first')), findsOneWidget);
  // Beside the fields, which scroll: what a start needs can be pressed as it comes.
  final button = find.descendant(of: signIn, matching: find.byKey(const Key('log-in-with-the-agent')));
  expect(button.hitTestable(), findsOneWidget);
}
