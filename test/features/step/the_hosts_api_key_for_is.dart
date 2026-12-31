import 'package:flutter_test/flutter_test.dart';

import '../support/carrying.dart';
import '../support/world.dart';

/// Usage: the host's API key for {'other-provider'} is {'its own'}
///
/// The other word is `the one carried`.
Future<void> theHostsApiKeyForIs(WidgetTester tester, String provider, String whose) async {
  final host = World.elsewhere as CarryingFakeBackend;
  expect(host.kindsOf(provider), contains('api-key'));
  expect(host.brought.contains('$provider-api-key') ? 'the one carried' : 'its own', whose);
}
