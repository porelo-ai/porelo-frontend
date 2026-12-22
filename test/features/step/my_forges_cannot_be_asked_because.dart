import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

import '../support/world.dart';

/// Usage: my forges cannot be asked because {'the vault is locked'}
Future<void> myForgesCannotBeAskedBecause(WidgetTester tester, String why) async {
  World.backend.sources.failing['ForgeRepositories'] = DaemonRefusal('Failed', {'message': why});
}
