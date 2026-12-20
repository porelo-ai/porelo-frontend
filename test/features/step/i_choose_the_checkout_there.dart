import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: I choose the checkout {'/home/me/src/tools'} there
Future<void> iChooseTheCheckoutThere(WidgetTester tester, String folder) => World.chooseACheckout(tester, folder);
