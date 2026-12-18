import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

import '../support/world.dart';

/// Usage: the subtrees of the checkout cannot be read because {'git is missing'}
Future<void> theSubtreesOfTheCheckoutCannotBeReadBecause(WidgetTester tester, String why) async {
  World.backend.sources.failing['Subtrees'] = VarlinkException('org.fuin.porelo.Tasks1.Failed', <String, dynamic>{
    'message': why,
  });
}
