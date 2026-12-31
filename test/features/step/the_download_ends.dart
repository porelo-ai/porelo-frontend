import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/downloads.dart';

/// Usage: the download ends
Future<void> theDownloadEnds(WidgetTester tester) => letItGoOn(tester, () {
  final said = tester.widget<Text>(find.byKey(const Key('status-line'))).data ?? '';
  return said.startsWith('Saved ') || said.startsWith('Not saved: ');
});
