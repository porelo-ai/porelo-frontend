import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

import '../support/world.dart';

/// Usage: the start is refused as the repository {'shop'} holds a submodule
Future<void> theStartIsRefusedAsTheRepositoryHoldsASubmodule(WidgetTester tester, String directory) async {
  World.backend.launch.addError(
    SourcesRefused(
      VarlinkException('org.fuin.porelo.Tasks1.SourcesRefused', <String, dynamic>{
        'sources': <dynamic>[
          <String, dynamic>{'directory': directory, 'outcome': 'SUBMODULE', 'detail': 'lib/x'},
        ],
      }),
    ),
  );
  await World.backend.launch.close();
  await World.settle(tester);
}
