import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

import '../support/world.dart';

/// Usage: the waiting push goes into the checkout {'/work/foo-2'} as {'porelo/migrate'}
Future<void> theWaitingPushGoesIntoTheCheckoutAs(WidgetTester tester, String checkout, String branch) async =>
    World.backend.theTargets[defaultProject] = WorkTarget(kind: WorkTarget.checkout, address: checkout, branch: branch);
