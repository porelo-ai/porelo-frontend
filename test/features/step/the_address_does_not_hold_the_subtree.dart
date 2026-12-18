import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

import '../support/world.dart';

/// Usage: the address does not hold the subtree
Future<void> theAddressDoesNotHoldTheSubtree(WidgetTester tester) async {
  World.backend.sources.failing['KeepSubtreeSource'] = NotThatSource(
    const VarlinkException('org.fuin.porelo.Tasks1.NotThatSource', <String, dynamic>{
      'address': 'it',
      'detail': 'the address does not hold the commit',
    }),
  );
}
