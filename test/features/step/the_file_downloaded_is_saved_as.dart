import 'package:flutter_test/flutter_test.dart';

import '../support/downloads.dart';

/// Usage: the file downloaded is saved as {'saved.pdf'}
Future<void> theFileDownloadedIsSavedAs(WidgetTester tester, String name) async => saveAs(name);
