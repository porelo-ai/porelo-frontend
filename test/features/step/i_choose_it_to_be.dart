import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: I choose it to be {'TOKEN'}
Future<void> iChooseItToBe(WidgetTester tester, String kind) async {
  // A kind is spelled in lower case with hyphens on the wire, as an adapter names it.
  await World.choose(tester, 'connection-kind', 'kind-${kind.toLowerCase().replaceAll('_', '-')}');
}
