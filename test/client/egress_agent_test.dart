@Tags(<String>['linux'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/egress.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_mock/mock_daemon.dart';

import '../support/said.dart';

/// Harm: dropping the chosen agent asks for another agent's grants or causes an ambiguous refusal.
void main() {
  late MockDaemon daemon;
  setUp(() async {
    daemon = MockDaemon();
    await daemon.start();
  });
  tearDown(() => daemon.stop());

  for (final agent in <String?>['ClAuDe', null]) {
    test(agent == null ? 'an unnamed agent is omitted' : 'the chosen agent is sent unchanged', () async {
      Map<String, dynamic>? asked;
      daemon.method('Egress', (parameters) {
        asked = parameters;
        return said(contract.EgressAnswer.fromJson).toJson();
      });
      final backend = PoreloBackend(Backend(socketPath: daemon.socketPath, label: 'mock'));
      await backend.open();
      await backend.egressOf('default', repository: 'api', agent: agent);
      expect(asked!['project'], 'default');
      expect(asked!['repository'], 'api');
      if (agent == null) {
        expect(asked!.containsKey('agent'), isFalse);
      } else {
        expect(asked!['agent'], agent);
      }
    });
  }
}
