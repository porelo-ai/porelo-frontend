import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../support/drafts.dart';

/// Usage: the opened copy is a PNG
Future<void> theOpenedCopyIsAPng(WidgetTester tester) async {
  final bytes = File(DraftsDesk.opened.single).readAsBytesSync();
  expect(bytes.take(8), <int>[0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a], reason: 'a drawing opens as a PNG');
}
