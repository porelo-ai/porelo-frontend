import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

import '../support/world.dart';

/// Usage: the machine hands out no drafts
Future<void> theMachineHandsOutNoDrafts(WidgetTester tester) async {
  World.backend.shownRefusal = const FeatureNotSupported('Shown');
}
