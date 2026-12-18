import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

import '../support/world.dart';

/// Usage: the checkout holds work that is not committed in {'a.txt, src/b.txt'}
Future<void> theCheckoutHoldsWorkThatIsNotCommittedIn(WidgetTester tester, String files) async {
  World.backend.sources.failing['PullSubtrees'] = CheckoutNotClean(
    VarlinkException('org.fuin.porelo.Tasks1.CheckoutNotClean', <String, dynamic>{
      'files': <String>[for (final each in files.split(',')) each.trim()],
    }),
  );
}
