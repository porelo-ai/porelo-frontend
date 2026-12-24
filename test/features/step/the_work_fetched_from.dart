import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

import '../support/world.dart';

/// Usage: the work {'porelo-checkout-shell'} fetched {'logo.png'} from {'https://forge.example/a/logo.png'}
Future<void> theWorkFetchedFrom(WidgetTester tester, String work, String name, String address) async {
  World.backend.placeFetched(
    work,
    HandedFile(name: name, bytes: 120, sha256: 'ab' * 32, by: 'somebody', fetchedFrom: address),
  );
  await World.settle(tester);
}
