import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../support/downloads.dart';

/// Usage: the file {'saved.md'} saved still holds {'older'}
Future<void> theFileSavedStillHolds(WidgetTester tester, String name, String holding) async {
  expect(File('${downloads.path}/$name').readAsStringSync(), holding);
  expect(downloads.listSync(), hasLength(1), reason: 'nothing of a download is left beside it');
}
