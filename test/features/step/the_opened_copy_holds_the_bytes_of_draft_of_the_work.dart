import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../support/drafts.dart';
import '../support/world.dart';

/// Usage: the opened copy holds the bytes of draft {1} of the work {'porelo-checkout-shell'}
Future<void> theOpenedCopyHoldsTheBytesOfDraftOfTheWork(WidgetTester tester, num number, String work) async {
  expect(
    File(DraftsDesk.opened.single).readAsBytesSync(),
    World.backend.draftBytes['$work/${number.toInt()}'],
    reason: 'what opens is what the machine sent, checked',
  );
}
