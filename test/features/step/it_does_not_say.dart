import 'package:flutter_test/flutter_test.dart';

import '../support/drafts.dart';

/// Usage: it does not say {'It is open and holds nothing'}
Future<void> itDoesNotSay(WidgetTester tester, String words) =>
    downTheTasksPage(tester, () => expect(find.textContaining(words), findsNothing));
