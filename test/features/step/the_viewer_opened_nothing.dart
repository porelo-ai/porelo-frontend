import 'package:flutter_test/flutter_test.dart';

import '../support/drafts.dart';

/// Usage: the viewer opened nothing
Future<void> theViewerOpenedNothing(WidgetTester tester) async {
  expect(DraftsDesk.opened, isEmpty, reason: 'a copy that is not what the machine named is never opened');
}
