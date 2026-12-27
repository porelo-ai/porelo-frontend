import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

import '../support/world.dart';

/// Usage: the waiting push goes to {'https://forge.example.org/acme/foo-2.git'}
Future<void> theWaitingPushGoesTo(WidgetTester tester, String address) async =>
    World.backend.theTargets[defaultProject] = WorkTarget(kind: WorkTarget.forge, address: address);
