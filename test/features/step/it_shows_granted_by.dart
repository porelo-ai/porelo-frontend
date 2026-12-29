import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: it shows {'pub.dev'} granted by {'set dart-packages'}
Future<void> itShowsGrantedBy(WidgetTester tester, String host, String origin) async {
  // Which source an address came from is the answer; the machine's own word for it stands in the detail.
  final detail = find.byKey(const Key('egress-where-read'));
  if (find.text('$host  ($origin)').evaluate().isEmpty) {
    await tester.ensureVisible(detail);
    await tester.tap(detail);
    await World.settle(tester);
  }
  expect(find.text('$host  ($origin)'), findsOneWidget);
}
