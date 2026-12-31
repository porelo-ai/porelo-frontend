import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../support/downloads.dart';
import '../support/world.dart';

/// Usage: the file {'saved.pdf'} saved is {'/workspace/report.pdf'} of {'porelo-checkout-shell'}
Future<void> theFileSavedIsOf(WidgetTester tester, String name, String path, String task) async {
  expect(File('${downloads.path}/$name').readAsBytesSync(), World.backend.inTheTask[path]);
  expect({for (final each in World.backend.partsOut) each.task}, {task});
  expect(downloads.listSync(), hasLength(1), reason: 'nothing of a download is left beside it');
}
