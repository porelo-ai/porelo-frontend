import 'package:flutter_test/flutter_test.dart';

import 'i_choose_the_command.dart';

/// Usage: I open central forges
Future<void> iOpenCentralForges(WidgetTester tester) =>
    iChooseTheCommand(tester, 'Central forges: where your repositories are, and their tokens');
