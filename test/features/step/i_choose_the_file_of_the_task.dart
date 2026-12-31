import 'package:flutter_test/flutter_test.dart';

import '../support/downloads.dart';

/// Usage: I choose the file {'/workspace/report.pdf'} of the task
Future<void> iChooseTheFileOfTheTask(WidgetTester tester, String path) => pressTheFile(tester, path);
