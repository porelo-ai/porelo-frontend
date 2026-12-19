import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: I look for a credential to add
Future<void> iLookForACredentialToAdd(WidgetTester tester) => World.addACredential(tester);
