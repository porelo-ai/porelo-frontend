import 'package:flutter_test/flutter_test.dart';

import '../support/downloads.dart';

/// Usage: the tasks hold the file {'/workspace/report.pdf'} of {300} bytes
Future<void> theTasksHoldTheFileOfBytes(WidgetTester tester, String path, num bytes) async =>
    putIntoTheTasks(path, bytes.toInt());
