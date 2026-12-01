import 'package:flutter_test/flutter_test.dart';

import '../support/drafts.dart';
import '../support/world.dart';

/// Usage: the work {'porelo-checkout-shell'} showed a {'png'} named {'chart.png'}
Future<void> theWorkShowedANamed(WidgetTester tester, String work, String kind, String name) async {
  final number = (World.backend.draftsNumbered[work] ?? 0) + 1;
  final bytes = draftBytesOf(kind);
  World.backend.showDraft(work, draftNamed(number, kind, bytes, name), bytes);
  await World.settle(tester);
}
