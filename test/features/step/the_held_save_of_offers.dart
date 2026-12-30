import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/held_saves.dart';

/// Usage: the held save of {'cart-move'} offers {'Resend and Drop'}
///
/// `Resend and Drop`, `Drop only`, or `Drop first and Resend anyway` (Drop the filled step, Resend named for what it
/// does), each enabled.
Future<void> theHeldSaveOfOffers(WidgetTester tester, String story, String offered) async {
  final resend = find.byKey(Key('held-save-resend ${heldSaveId(story)}'));
  final drop = find.byKey(Key('held-save-drop ${heldSaveId(story)}'));
  expect(drop, findsOneWidget);
  expect(tester.widget<ButtonStyleButton>(drop).onPressed, isNotNull);
  switch (offered) {
    case 'Resend and Drop':
      expect(tester.widget(drop), isA<TextButton>());
      expect(resend, findsOneWidget);
      expect(tester.widget<TextButton>(resend).onPressed, isNotNull);
      expect(find.descendant(of: resend, matching: find.text('Resend')), findsOneWidget);
    case 'Drop only':
      expect(resend, findsNothing);
      expect(find.byKey(Key('held-save-resave ${heldSaveId(story)}')), findsNothing);
    case 'Drop first and Resend anyway':
      expect(tester.widget(drop), isA<FilledButton>());
      expect(resend, findsOneWidget);
      expect(tester.widget<TextButton>(resend).onPressed, isNotNull);
      expect(find.descendant(of: resend, matching: find.text('Resend anyway')), findsOneWidget);
    default:
      fail('no such offer: $offered');
  }
}
