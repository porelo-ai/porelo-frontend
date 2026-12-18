import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the checkout of {'porelo-checkout-migrate'} was made by Porelo
Future<void> theCheckoutOfWasMadeByPorelo(WidgetTester tester, String work) async {
  World.backend.sayOfTask(work, const <String, dynamic>{
    'checkoutMade': <String, dynamic>{'path': '/srv/checkouts/all', 'project': 'checkout', 'repository': 'all'},
  });
  await World.settle(tester);
}
