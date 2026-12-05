import 'package:flutter_test/flutter_test.dart';

import '../support/drafts.dart';

/// Usage: no copy is named after {'chart'}
Future<void> noCopyIsNamedAfter(WidgetTester tester, String part) async {
  final names = DraftsDesk.drafts.existsSync()
      ? DraftsDesk.drafts
            .listSync(recursive: true)
            .map((entry) => entry.uri.pathSegments.lastWhere((each) => each.isNotEmpty))
            .toList()
      : const <String>[];
  expect(names, isNotEmpty, reason: 'the search is shown to find the copy that is there');
  expect(names.where((name) => name.contains(part)), isEmpty, reason: 'nothing the task wrote names a file here');
  expect(DraftsDesk.opened.where((path) => path.contains(part)), isEmpty, reason: 'nor reaches the opener');
}
