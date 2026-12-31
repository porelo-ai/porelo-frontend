import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../support/downloads.dart';

/// Usage: a file {'saved.md'} holding {'older'} stands there
Future<void> aFileHoldingStandsThere(WidgetTester tester, String name, String holding) async =>
    File('${downloads.path}/$name').writeAsStringSync(holding);
